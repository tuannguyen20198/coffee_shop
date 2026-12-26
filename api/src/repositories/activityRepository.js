// Ghi và đọc nhật ký hoạt động. Ngày, giờ theo giờ Việt Nam.
const db = require('./db');

const VN = "AT TIME ZONE 'Asia/Ho_Chi_Minh'";

// detail: { entity, entityId, before, after } của thứ bị sửa.
async function add(client, userId, kind, message, { entity = null, entityId = null, before = null, after = null } = {}) {
  await client.query(
    'INSERT INTO pos_activity (user_id, kind, message, entity, entity_id, before, after) VALUES ($1, $2, $3, $4, $5, $6, $7)',
    [userId, kind, message, entity, entityId, before && JSON.stringify(before), after && JSON.stringify(after)],
  );
}

// Đơn bị hủy trong ngày. Đơn bàn tự hủy vì bỏ hết món thì đã hiện ở phần bỏ món.
async function cancelled(day) {
  const { rows } = await db.query(
    `SELECT o.cancelled_at AS at, to_char(o.cancelled_at ${VN}, 'HH24:MI') AS time, u.email AS actor,
            o.order_code, o.total, o.cancel_reason, o.paid_at IS NOT NULL AS was_paid
       FROM pos_orders o LEFT JOIN users u ON u.id = o.cancelled_by
      WHERE (o.cancelled_at ${VN})::date = $1::date
        AND NOT (o.source = 'table' AND o.total = 0)`,
    [day],
  );
  return rows;
}

async function removedItems(day) {
  const { rows } = await db.query(
    `SELECT r.removed_at AS at, to_char(r.removed_at ${VN}, 'HH24:MI') AS time, u.email AS actor,
            r.product_name, r.quantity, r.line_total, r.served, o.order_code, t.name AS table_name
       FROM pos_removed_items r
       JOIN pos_orders o ON o.id = r.order_id
       LEFT JOIN pos_tables t ON t.id = o.table_id
       LEFT JOIN users u ON u.id = r.removed_by
      WHERE (r.removed_at ${VN})::date = $1::date`,
    [day],
  );
  return rows;
}

async function changes(day) {
  const { rows } = await db.query(
    `SELECT a.at, to_char(a.at ${VN}, 'HH24:MI') AS time, u.email AS actor, a.kind, a.message, a.before, a.after
       FROM pos_activity a LEFT JOIN users u ON u.id = a.user_id
      WHERE (a.at ${VN})::date = $1::date`,
    [day],
  );
  return rows;
}

module.exports = { add, cancelled, removedItems, changes };
