// Sổ nợ: số còn nợ = tổng đơn bán nợ chưa hủy − tổng các lần trả, theo số điện thoại.
const db = require('./db');

const VN = "AT TIME ZONE 'Asia/Ho_Chi_Minh'";
const LEDGER = `(
  SELECT customer_phone AS phone, total AS amount FROM pos_orders WHERE payment_method = 'debt' AND status <> 'cancelled'
  UNION ALL
  SELECT phone, -amount FROM pos_debt_payments)`;
// Tên lấy theo đơn nợ mới nhất của số đó.
const NAME = `(SELECT customer_name FROM pos_orders WHERE payment_method = 'debt' AND customer_phone = l.phone
  ORDER BY id DESC LIMIT 1)`;

// Người còn nợ (hoặc quán còn giữ dư vì đơn đã trả bị hủy), nợ nhiều trước.
async function list() {
  const { rows } = await db.query(
    `SELECT l.phone, ${NAME} AS name, sum(l.amount)::int AS balance
       FROM ${LEDGER} l GROUP BY l.phone HAVING sum(l.amount) <> 0 ORDER BY balance DESC, name`,
  );
  return rows;
}

async function find(phone, client = db) {
  const { rows } = await client.query(
    `SELECT l.phone, ${NAME} AS name, sum(l.amount)::int AS balance FROM ${LEDGER} l WHERE l.phone = $1 GROUP BY l.phone`,
    [phone],
  );
  return rows[0];
}

// 50 dòng gần nhất: đơn ghi nợ (dương) và lần trả (âm).
async function entries(phone) {
  const { rows } = await db.query(
    `SELECT to_char(at ${VN}, 'DD/MM HH24:MI') AS time, amount, label FROM (
       SELECT created_at AS at, total AS amount, order_code AS label
         FROM pos_orders WHERE payment_method = 'debt' AND status <> 'cancelled' AND customer_phone = $1
       UNION ALL
       SELECT created_at, -amount, CASE method WHEN 'cash' THEN 'Trả tiền mặt' ELSE 'Trả chuyển khoản' END
         FROM pos_debt_payments WHERE phone = $1
     ) e ORDER BY at DESC LIMIT 50`,
    [phone],
  );
  return rows;
}

async function findPayment(client, requestId) {
  return (await client.query('SELECT phone FROM pos_debt_payments WHERE request_id = $1', [requestId])).rows[0];
}

async function addPayment(client, p) {
  await client.query(
    'INSERT INTO pos_debt_payments (request_id, phone, amount, method, created_by) VALUES ($1, $2, $3, $4, $5)',
    [p.requestId, p.phone, p.amount, p.method, p.userId],
  );
}

module.exports = { list, find, entries, findPayment, addPayment };
