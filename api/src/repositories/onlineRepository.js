// Đơn online: các câu đọc ghi riêng, ngoài phần chung ở posRepository.
const db = require('./db');

const VN = "AT TIME ZONE 'Asia/Ho_Chi_Minh'";

async function countOpenByPhone(client, phone) {
  const { rows } = await client.query(
    `SELECT count(*)::int AS n FROM pos_orders
      WHERE source = 'online' AND customer_phone = $1 AND status = 'pending' AND (created_at ${VN})::date = (now() ${VN})::date`,
    [phone],
  );
  return rows[0].n;
}

// pickupTime là giờ 'HH:MM' của hôm nay (giờ Việt Nam). Đơn chưa thu tiền: tạm ghi 'cash', thu mới chốt cách trả.
async function insert(client, o, lines) {
  const { rows } = await client.query(
    `INSERT INTO pos_orders (order_code, request_id, status, payment_method, total, note, discount_code, discount,
                             source, customer_name, customer_phone, pickup_at, progress, delivery_address, delivery_fee, delivery_zone)
     VALUES ($1, $2, 'pending', 'cash', $3, $4, $5, $6, 'online', $7, $8,
             (((now() ${VN})::date + $9::time) ${VN}), 'new', $10, $11, $12) RETURNING id`,
    [o.orderCode, o.requestId, o.total, o.note, o.discountCode, o.discount, o.customerName, o.phone, o.pickupTime, o.address, o.deliveryFee, o.zoneName],
  );
  for (const l of lines) {
    await client.query(
      `INSERT INTO pos_order_items (order_id, product_id, product_name, toppings, note, unit_price, quantity, line_total)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
      [rows[0].id, l.product_id, l.product_name, JSON.stringify(l.toppings), l.note, l.unit_price, l.quantity, l.line_total],
    );
  }
}

async function advance(code, progress) {
  const { rowCount } = await db.query(
    "UPDATE pos_orders SET progress = $2 WHERE order_code = $1 AND source = 'online' AND status = 'pending'"
      + " AND ($2::text <> 'delivering' OR delivery_address IS NOT NULL)",
    [code, progress],
  );
  return rowCount > 0;
}

// Thu tiền khi khách đến lấy. Người thu được ghi là người tạo đơn.
async function collect(client, code, userId, method) {
  const { rowCount } = await client.query(
    `UPDATE pos_orders SET status = 'paid', payment_method = $3, created_by = $2,
            cash_received = CASE WHEN $3 = 'cash' THEN total END
      WHERE order_code = $1 AND source = 'online' AND status = 'pending'`,
    [code, userId, method],
  );
  return rowCount > 0;
}

module.exports = { countOpenByPhone, insert, advance, collect };
