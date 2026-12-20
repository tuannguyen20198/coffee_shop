// Đọc ghi bảng orders và order_items.
const db = require('./db');

const ORDER_COLUMNS = `o.id, o.order_code, o.user_id, o.request_id, o.status, o.pickup_at, o.payment_method,
  o.payment_deadline, o.paid_at, o.voucher_id, o.voucher_code, o.subtotal, o.voucher_discount,
  o.points_used, o.points_discount, o.total, o.note, o.picked_up_at, o.cancelled_at, o.cancel_reason, o.created_at`;

// Mã đơn CPG-0001, CPG-0002… Khóa riêng (advisory lock, tự mở khi giao dịch xong) để hai đơn
// cùng lúc không lấy trùng số.
async function nextOrderCode(client) {
  await client.query("SELECT pg_advisory_xact_lock(hashtext('orders.order_code'))");
  const { rows } = await client.query(
    `SELECT coalesce(max(substring(order_code FROM 5)::int), 0) + 1 AS n
       FROM orders
      WHERE order_code ~ '^CPG-[0-9]+$'`,
  );
  return `CPG-${String(rows[0].n).padStart(4, '0')}`;
}

// Hạn trả VietQR tính bằng giờ của database: 15 phút sau lúc đặt (UC14).
async function insertOrder(client, o) {
  const { rows } = await client.query(
    `INSERT INTO orders (order_code, user_id, request_id, status, pickup_at, payment_method, payment_deadline,
                         voucher_id, voucher_code, subtotal, voucher_discount, points_used, points_discount,
                         total, note)
     VALUES ($1, $2, $3, 'placed', $4, $5,
             CASE WHEN $5 = 'vietqr' THEN now() + interval '15 minutes' END,
             $6, $7, $8, $9, $10, $11, $12, $13)
     RETURNING id`,
    [o.orderCode, o.userId, o.requestId, o.pickupAt, o.paymentMethod, o.voucherId, o.voucherCode,
      o.subtotal, o.voucherDiscount, o.pointsUsed, o.pointsDiscount, o.total, o.note],
  );
  return rows[0].id;
}

async function insertItems(client, orderId, lines) {
  for (const l of lines) {
    await client.query(
      `INSERT INTO order_items (order_id, product_id, product_name, base_price, options, unit_price, quantity, line_total)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
      [orderId, l.product_id, l.product_name, l.base_price, JSON.stringify(l.options), l.unit_price, l.quantity, l.line_total],
    );
  }
}

async function attachItems(order, client) {
  if (!order) return null;
  const { rows } = await client.query(
    `SELECT product_id, product_name, options, unit_price, quantity, line_total
       FROM order_items WHERE order_id = $1 ORDER BY id`,
    [order.id],
  );
  return { ...order, items: rows };
}

async function findById(id, client = db) {
  const { rows } = await client.query(`SELECT ${ORDER_COLUMNS} FROM orders o WHERE o.id = $1`, [id]);
  return attachItems(rows[0], client);
}

async function findByRequestId(userId, requestId, client = db) {
  const { rows } = await client.query(
    `SELECT ${ORDER_COLUMNS} FROM orders o WHERE o.user_id = $1 AND o.request_id = $2`,
    [userId, requestId],
  );
  return attachItems(rows[0], client);
}

// forUpdate: khóa dòng đơn tới hết giao dịch, để hai người bấm cùng lúc (hủy và bắt đầu pha) xếp hàng.
async function findByCode(orderCode, { client = db, forUpdate = false } = {}) {
  const sql = forUpdate
    ? `SELECT ${ORDER_COLUMNS} FROM orders o WHERE o.order_code = $1 FOR UPDATE`
    : `SELECT ${ORDER_COLUMNS} FROM orders o WHERE o.order_code = $1`;
  const { rows } = await client.query(sql, [orderCode]);
  return attachItems(rows[0], client);
}

// Một trang đơn của một khách, mới nhất trước; item_count = tổng số ly/cái.
// statuses = null: mọi trạng thái; có danh sách thì chỉ lấy đơn đang ở các trạng thái đó.
// Xếp thêm theo id để hai đơn cùng giờ tạo không nhảy qua lại giữa các trang.
async function listByUser(userId, { statuses = null, limit, offset = 0 }) {
  const { rows } = await db.query(
    `SELECT o.order_code, o.status, o.payment_method, o.paid_at, o.pickup_at, o.total, o.created_at,
            (SELECT coalesce(sum(i.quantity), 0) FROM order_items i WHERE i.order_id = o.id) AS item_count
       FROM orders o
      WHERE o.user_id = $1
        AND ($2::text[] IS NULL OR o.status = ANY($2::text[]))
      ORDER BY o.created_at DESC, o.id DESC
      LIMIT $3 OFFSET $4`,
    [userId, statuses, limit, offset],
  );
  return rows;
}

// Tổng số đơn của khách sau khi lọc (cùng điều kiện với listByUser), để biết có bao nhiêu trang.
async function countByUser(userId, { statuses = null } = {}) {
  const { rows } = await db.query(
    `SELECT count(*)::int AS total
       FROM orders o
      WHERE o.user_id = $1
        AND ($2::text[] IS NULL OR o.status = ANY($2::text[]))`,
    [userId, statuses],
  );
  return rows[0].total;
}

// Việc 24: mọi đơn quán chưa giao xong (đã đặt / đang pha / xong), giờ lấy sớm nhất trước, kèm món của từng đơn.
// Xếp thêm theo id để hai đơn cùng giờ lấy luôn đứng cùng thứ tự.
async function listOpenForShop() {
  const { rows } = await db.query(
    `SELECT o.order_code, o.status, o.payment_method, o.paid_at, o.pickup_at, o.note, o.created_at,
            (SELECT coalesce(json_agg(json_build_object('product_name', i.product_name, 'options', i.options,
                                                        'quantity', i.quantity) ORDER BY i.id), '[]'::json)
               FROM order_items i WHERE i.order_id = o.id) AS items
       FROM orders o
      WHERE o.status = ANY($1::text[])
      ORDER BY o.pickup_at, o.id`,
    [['placed', 'preparing', 'ready']],
  );
  return rows;
}

async function markCancelled(client, orderId, reason) {
  await client.query(
    `UPDATE orders SET status = 'cancelled', cancelled_at = now(), cancel_reason = $2, updated_at = now()
      WHERE id = $1`,
    [orderId, reason],
  );
}

async function markPickedUp(client, orderId, staffId) {
  await client.query(
    `UPDATE orders SET status = 'picked_up', picked_up_at = now(), picked_up_by = $2, updated_at = now()
      WHERE id = $1`,
    [orderId, staffId],
  );
}

// Chỉ dùng cho preparing / ready; hủy và giao có hàm riêng vì phải ghi thêm cột.
async function setStatus(client, orderId, status) {
  await client.query('UPDATE orders SET status = $2, updated_at = now() WHERE id = $1', [orderId, status]);
}

module.exports = {
  nextOrderCode, insertOrder, insertItems, findById, findByRequestId, findByCode, listByUser, countByUser, listOpenForShop,
  markCancelled, markPickedUp, setStatus,
};
