// Nhà cung cấp, phiếu nhập hàng, trả nợ.
const db = require('./db');
const { toVnIso } = require('../services/time');
const { receive } = require('./stockRepository');

const VN = "AT TIME ZONE 'Asia/Ho_Chi_Minh'";
const COLUMNS = 'id, name, phone, note, is_hidden';
// Còn nợ = tổng phiếu chưa hủy − tổng tiền đã trả còn hiệu lực.
const BALANCE = `(coalesce((SELECT sum(total) FROM pos_purchases p WHERE p.supplier_id = s.id AND p.cancelled_at IS NULL), 0)
  - coalesce((SELECT sum(amount) FROM pos_supplier_payments y WHERE y.supplier_id = s.id AND y.voided_at IS NULL), 0))::int`;

async function list(client = db) {
  return (await client.query(`SELECT ${COLUMNS}, ${BALANCE} AS balance FROM pos_suppliers s ORDER BY is_hidden, name`)).rows;
}

async function find(client, id) {
  return (await client.query(`SELECT ${COLUMNS}, ${BALANCE} AS balance FROM pos_suppliers s WHERE id = $1`, [id])).rows[0];
}

async function insert(client, s) {
  return (await client.query(`INSERT INTO pos_suppliers (name, phone, note) VALUES ($1, $2, $3) RETURNING ${COLUMNS}`,
    [s.name, s.phone, s.note])).rows[0];
}

// Ô không gửi thì giữ nguyên.
async function update(client, id, s) {
  return (await client.query(
    `UPDATE pos_suppliers SET name = coalesce($2, name), phone = CASE WHEN $3 THEN $4 ELSE phone END,
            note = CASE WHEN $5 THEN $6 ELSE note END, is_hidden = coalesce($7, is_hidden)
      WHERE id = $1 RETURNING ${COLUMNS}`,
    [id, s.name ?? null, s.phone !== undefined, s.phone ?? null, s.note !== undefined, s.note ?? null, s.is_hidden ?? null],
  )).rows[0];
}

async function payments(supplierId) {
  const { rows } = await db.query(
    `SELECT id, amount, method, purchase_id, to_char(created_at ${VN}, 'DD/MM HH24:MI') AS time
       FROM pos_supplier_payments WHERE supplier_id = $1 AND voided_at IS NULL ORDER BY id DESC LIMIT 50`,
    [supplierId],
  );
  return rows;
}

const PURCHASE = `SELECT p.id, p.supplier_id, s.name AS supplier_name, to_char(p.purchased_on, 'YYYY-MM-DD') AS purchased_on,
    p.total, p.note, p.cancelled_at, p.cancel_reason,
    coalesce((SELECT sum(amount) FROM pos_supplier_payments y WHERE y.purchase_id = p.id AND y.voided_at IS NULL), 0)::int AS paid,
    (SELECT json_agg(json_build_object('ingredient_id', i.ingredient_id, 'name', g.name, 'unit', g.unit,
              'quantity', i.quantity::float8, 'unit_price', i.unit_price, 'line_total', i.line_total) ORDER BY i.id)
       FROM pos_purchase_items i JOIN ingredients g ON g.id = i.ingredient_id WHERE i.purchase_id = p.id) AS items
  FROM pos_purchases p LEFT JOIN pos_suppliers s ON s.id = p.supplier_id`;
const format = (p) => p && { ...p, cancelled_at: p.cancelled_at && toVnIso(p.cancelled_at) };

async function purchases() {
  return (await db.query(`${PURCHASE} ORDER BY p.purchased_on DESC, p.id DESC LIMIT 100`)).rows.map(format);
}

async function findPurchase(client, id) {
  return format((await client.query(`${PURCHASE} WHERE p.id = $1`, [id])).rows[0]);
}

async function purchaseByRequest(client, requestId) {
  return (await client.query('SELECT id FROM pos_purchases WHERE request_id = $1', [requestId])).rows[0];
}

// Ngày của lần nhập kho = ngày mua (giữ giờ hiện tại), để báo cáo tính đúng kỳ.
const MOVE_AT = `((($4::date) + (now() ${VN})::time) ${VN})`;

async function insertPurchase(client, p) {
  const { rows } = await client.query(
    `INSERT INTO pos_purchases (request_id, supplier_id, purchased_on, total, note, created_by)
     VALUES ($1, $2, $3, $4, $5, $6) RETURNING id`,
    [p.requestId, p.supplierId, p.purchasedOn, p.total, p.note, p.userId],
  );
  const purchaseId = rows[0].id;
  // Theo thứ tự mã để hai phiếu cùng lúc không khóa chéo nhau.
  for (const i of [...p.items].sort((a, b) => a.ingredient_id - b.ingredient_id)) {
    await client.query(
      'INSERT INTO pos_purchase_items (purchase_id, ingredient_id, quantity, unit_price, line_total) VALUES ($1, $2, $3, $4, $5)',
      [purchaseId, i.ingredient_id, i.quantity, i.unit_price, i.line_total],
    );
    await client.query(
      `INSERT INTO stock_moves (ingredient_id, kind, quantity, created_at, unit_price, created_by, purchase_id)
       VALUES ($1, 'in', $2, ${MOVE_AT}, $3, $5, $6)`,
      [i.ingredient_id, i.quantity, i.unit_price, p.purchasedOn, p.userId, purchaseId],
    );
    await receive(client, i.ingredient_id, i.quantity, i.unit_price);
  }
  return purchaseId;
}

async function insertPayment(client, p) {
  await client.query(
    `INSERT INTO pos_supplier_payments (request_id, supplier_id, purchase_id, amount, method, created_by)
     VALUES ($1, $2, $3, $4, $5, $6)`,
    [p.requestId, p.supplierId, p.purchaseId ?? null, p.amount, p.method, p.userId],
  );
}

async function findPayment(client, requestId) {
  return (await client.query('SELECT supplier_id FROM pos_supplier_payments WHERE request_id = $1', [requestId])).rows[0];
}

// Hủy phiếu nhập sai: trừ lại kho, bỏ số tiền trả kèm phiếu. Giá nhập quay về lần nhập còn hiệu lực gần nhất.
async function cancelPurchase(client, id, userId, reason) {
  const done = await client.query(
    'UPDATE pos_purchases SET cancelled_at = now(), cancelled_by = $2, cancel_reason = $3 WHERE id = $1 AND cancelled_at IS NULL',
    [id, userId, reason],
  );
  if (done.rowCount === 0) return false;
  const { rows: moves } = await client.query(
    "SELECT ingredient_id, quantity, unit_price, created_at FROM stock_moves WHERE purchase_id = $1 AND kind = 'in' ORDER BY ingredient_id",
    [id],
  );
  for (const m of moves) {
    // Dòng nhập số âm cùng ngày, để giá trị hàng đã mua của kỳ đó trừ lại.
    await client.query(
      `INSERT INTO stock_moves (ingredient_id, kind, quantity, unit_price, note, created_by, created_at, purchase_id)
       VALUES ($1, 'in', -($2::numeric), $3, 'Hủy phiếu nhập', $4, $5, $6)`,
      [m.ingredient_id, m.quantity, m.unit_price, userId, m.created_at, id],
    );
    // Gỡ lô này ra khỏi giá bình quân; không gỡ được (đã dùng gần hết) thì giữ giá bình quân hiện tại.
    await client.query(
      `UPDATE ingredients g SET stock = stock - $2::numeric,
              avg_cost = CASE WHEN stock - $2::numeric > 0 AND stock * avg_cost - $2::numeric * $3::int > 0
                              THEN (stock * avg_cost - $2::numeric * $3::int) / (stock - $2::numeric) ELSE avg_cost END,
              unit_cost = coalesce((
         SELECT s.unit_price FROM stock_moves s LEFT JOIN pos_purchases p ON p.id = s.purchase_id
          WHERE s.ingredient_id = g.id AND s.kind = 'in' AND s.quantity > 0 AND s.unit_price IS NOT NULL AND p.cancelled_at IS NULL
          ORDER BY s.id DESC LIMIT 1), unit_cost)
        WHERE g.id = $1`,
      [m.ingredient_id, m.quantity, m.unit_price],
    );
  }
  await client.query('UPDATE pos_supplier_payments SET voided_at = now() WHERE purchase_id = $1 AND voided_at IS NULL', [id]);
  return true;
}

module.exports = {
  list, find, insert, update, payments, purchases, findPurchase, purchaseByRequest, insertPurchase, insertPayment, findPayment,
  cancelPurchase,
};
