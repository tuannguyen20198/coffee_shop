// Phiếu bếp: món chưa làm xong của bàn, đơn online và đơn mang về hôm nay.
const db = require('./db');

const VN = "AT TIME ZONE 'Asia/Ho_Chi_Minh'";
// Món nào còn phải làm: bàn thì món chưa bưng ra; online chưa thu và chưa xong; mang về bán hôm nay chưa bấm xong.
const WAITING = `(
     (o.source = 'table' AND o.status = 'pending' AND NOT i.served)
  OR (o.source = 'table' AND o.status = 'paid' AND o.request_id LIKE 'split:%' AND NOT i.served
      AND (o.created_at ${VN})::date = (now() ${VN})::date)
  OR (o.source = 'online' AND o.status = 'pending' AND o.progress IN ('new','preparing'))
  OR (o.source = 'counter' AND o.status = 'paid' AND o.kitchen_done_at IS NULL
      AND (o.created_at ${VN})::date = (now() ${VN})::date))`;

async function tickets() {
  const { rows } = await db.query(
    `SELECT o.order_code, o.source, o.progress, o.note, t.name AS table_name, o.customer_name,
            coalesce(o.pickup_at, min(i.added_at)) AS due_at,
            json_agg(json_build_object('id', i.id, 'product_name', i.product_name, 'quantity', i.quantity,
                     'toppings', i.toppings, 'note', i.note, 'parts', i.parts) ORDER BY i.id) AS items
       FROM pos_orders o JOIN pos_order_items i ON i.order_id = o.id LEFT JOIN pos_tables t ON t.id = o.table_id
      WHERE ${WAITING}
      GROUP BY o.id, t.name ORDER BY due_at, o.id`,
  );
  return rows;
}

// Chỉ đánh dấu đúng các món đang hiện trên phiếu: món gọi thêm sau đó vẫn còn lại.
async function done(client, code, itemIds) {
  const { rows } = await client.query('SELECT id, source FROM pos_orders WHERE order_code = $1', [code]);
  const order = rows[0];
  if (!order) return false;
  if (order.source === 'table') {
    await client.query('UPDATE pos_order_items SET served = true WHERE order_id = $1 AND id = ANY($2::bigint[])', [order.id, itemIds]);
  } else if (order.source === 'online') {
    await client.query("UPDATE pos_orders SET progress = 'ready' WHERE id = $1 AND status = 'pending'", [order.id]);
  } else {
    await client.query('UPDATE pos_orders SET kitchen_done_at = now() WHERE id = $1', [order.id]);
  }
  return true;
}

module.exports = { tickets, done };
