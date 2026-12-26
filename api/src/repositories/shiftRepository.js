// Ca bán hàng và đối soát tiền mặt.
const db = require('./db');
const { toVnIso } = require('../services/time');

// difference: dư (+) hay hụt (−) so với số phải có; ca còn mở thì chưa có.
const format = (s) => s && {
  ...s, opened_at: toVnIso(s.opened_at), closed_at: s.closed_at && toVnIso(s.closed_at),
  difference: s.counted_cash === null ? null : s.counted_cash - s.expected_cash,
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
  // Khách trả nợ bằng tiền mặt trong ca cũng nằm trong ngăn kéo.
  const debts = await client.query(
    `SELECT coalesce(sum(p.amount), 0)::int AS paid FROM pos_debt_payments p JOIN pos_shifts s ON p.created_at >= s.opened_at
      WHERE s.id = $1 AND p.method = 'cash'`,
    [shiftId],
  );
  return { ...rows[0], cash_sales: rows[0].cash_sales + debts.rows[0].paid };
}

async function close(client, shiftId, s) {
  await client.query(
    `UPDATE pos_shifts SET closed_at = now(), closed_by = $2, cash_sales = $3, refunds = $4, paid_out = $5,
            expected_cash = $6, counted_cash = $7, note = $8 WHERE id = $1`,
    [shiftId, s.userId, s.cashSales, s.refunds, s.paidOut, s.expected, s.counted, s.note],
  );
}

module.exports = { current, find, recent, open, cashFlow, close };
