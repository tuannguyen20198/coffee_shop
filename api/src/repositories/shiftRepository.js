// Ca bán hàng và đối soát tiền mặt.
const db = require('./db');
const { toVnIso } = require('../services/time');

// Tiền phải vào tài khoản trong ca: bán chuyển khoản và khách trả nợ bằng chuyển khoản.
const expectedTransfer = (s) => (s.transfer_sales === null || s.transfer_sales === undefined
  ? null : s.transfer_sales + s.debt_repaid_transfer);

// difference: dư (+) hay hụt (−) so với số phải có; chưa đếm thì chưa có.
const format = (s) => s && {
  ...s, opened_at: toVnIso(s.opened_at), closed_at: s.closed_at && toVnIso(s.closed_at),
  difference: s.counted_cash === null ? null : s.counted_cash - s.expected_cash,
  expected_transfer: expectedTransfer(s),
  transfer_difference: s.counted_transfer === null || expectedTransfer(s) === null
    ? null : s.counted_transfer - expectedTransfer(s),
};
const SELECT = `SELECT s.*, o.email AS opened_by_email, c.email AS closed_by_email
  FROM pos_shifts s LEFT JOIN users o ON o.id = s.opened_by LEFT JOIN users c ON c.id = s.closed_by`;

async function current(client = db) {
  return format((await client.query(`${SELECT} WHERE s.closed_at IS NULL`)).rows[0]);
}

async function find(id) {
  return format((await db.query(`${SELECT} WHERE s.id = $1`, [id])).rows[0]);
}

async function recent() {
  return (await db.query(`${SELECT} WHERE s.closed_at IS NOT NULL ORDER BY s.id DESC LIMIT 30`)).rows.map(format);
}

async function open(userId, openingCash) {
  const { rows } = await db.query('INSERT INTO pos_shifts (opened_by, opening_cash) VALUES ($1, $2) RETURNING id', [userId, openingCash]);
  return rows[0].id;
}

// Tiền mặt thu trong ca, và tiền phải trả lại cho đơn thu từ ca trước nhưng hủy trong ca này.
async function cashFlow(client, shiftId) {
  const { rows } = await client.query(
    `SELECT coalesce(sum(o.total) FILTER (WHERE o.status = 'paid' AND o.paid_at >= s.opened_at), 0)::int AS cash_sales,
            coalesce(sum(o.total) FILTER (WHERE o.status = 'cancelled' AND o.paid_at < s.opened_at
                                            AND o.cancelled_at >= s.opened_at), 0)::int AS refunds
       FROM pos_shifts s LEFT JOIN pos_orders o ON o.payment_method = 'cash' AND o.paid_at IS NOT NULL
      WHERE s.id = $1`,
    [shiftId],
  );
  // Chuyển khoản và bán nợ không nằm trong ngăn kéo, đối soát riêng.
  const others = await client.query(
    `SELECT coalesce(sum(o.total) FILTER (WHERE o.payment_method = 'vietqr' AND o.status = 'paid'
                                           AND o.paid_at >= s.opened_at), 0)::int AS transfer_sales,
            coalesce(sum(o.total) FILTER (WHERE o.payment_method = 'debt' AND o.status <> 'cancelled'
                                           AND o.paid_at >= s.opened_at), 0)::int AS debt_sales
       FROM pos_shifts s LEFT JOIN pos_orders o ON o.payment_method IN ('vietqr','debt')
      WHERE s.id = $1`,
    [shiftId],
  );
  const debts = await client.query(
    `SELECT coalesce(sum(p.amount) FILTER (WHERE p.method = 'cash'), 0)::int AS debt_repaid_cash,
            coalesce(sum(p.amount) FILTER (WHERE p.method = 'vietqr'), 0)::int AS debt_repaid_transfer
       FROM pos_debt_payments p JOIN pos_shifts s ON p.created_at >= s.opened_at
      WHERE s.id = $1`,
    [shiftId],
  );
  // Trả nhà cung cấp bằng tiền trong ngăn kéo.
  const suppliers = await client.query(
    `SELECT coalesce(sum(p.amount), 0)::int AS supplier_cash
       FROM pos_supplier_payments p JOIN pos_shifts s ON p.created_at >= s.opened_at
      WHERE s.id = $1 AND p.method = 'drawer' AND p.voided_at IS NULL`,
    [shiftId],
  );
  // Khách trả nợ bằng tiền mặt trong ca cũng nằm trong ngăn kéo.
  return {
    ...suppliers.rows[0],
    ...rows[0], ...others.rows[0], ...debts.rows[0],
    cash_sales: rows[0].cash_sales + debts.rows[0].debt_repaid_cash,
  };
}

async function close(client, shiftId, s) {
  await client.query(
    `UPDATE pos_shifts SET closed_at = now(), closed_by = $2, cash_sales = $3, refunds = $4, paid_out = $5,
            expected_cash = $6, counted_cash = $7, note = $8, transfer_sales = $9, debt_sales = $10,
            debt_repaid_cash = $11, debt_repaid_transfer = $12, counted_transfer = $13, supplier_cash = $14 WHERE id = $1`,
    [shiftId, s.userId, s.cashSales, s.refunds, s.paidOut, s.expected, s.counted, s.note, s.flow.transfer_sales,
      s.flow.debt_sales, s.flow.debt_repaid_cash, s.flow.debt_repaid_transfer, s.countedTransfer,
      s.flow.supplier_cash],
  );
}

// Chủ quán nhập (hoặc sửa) số tiền chuyển khoản của một ca đã chốt. Trả số cũ; ca không hợp lệ thì undefined.
async function setCountedTransfer(client, id, amount) {
  const { rows } = await client.query(
    'SELECT counted_transfer FROM pos_shifts WHERE id = $1 AND closed_at IS NOT NULL AND transfer_sales IS NOT NULL FOR UPDATE',
    [id],
  );
  if (!rows[0]) return undefined;
  await client.query('UPDATE pos_shifts SET counted_transfer = $2 WHERE id = $1', [id, amount]);
  return rows[0];
}

module.exports = { current, find, recent, open, cashFlow, close, setCountedTransfer };
