// Điểm của một số điện thoại, tính từ đơn: phần cơm đã trả tiền trừ điểm đã đổi (đơn hủy không tính).
const db = require('./db');

// Phần được tặng không sinh điểm: đơn có đổi điểm bị trừ 1.
async function balances(phones, client = db) {
  const { rows } = await client.query(
    `SELECT o.customer_phone AS phone,
            (coalesce(sum((SELECT coalesce(sum(i.points * i.quantity), 0) FROM pos_order_items i WHERE i.order_id = o.id)
                          - CASE WHEN o.points_used > 0 THEN 1 ELSE 0 END) FILTER (WHERE o.status = 'paid'), 0)
             - coalesce(sum(o.points_used) FILTER (WHERE o.status <> 'cancelled'), 0))::int AS points
       FROM pos_orders o WHERE o.customer_phone = ANY($1::text[]) GROUP BY o.customer_phone`,
    [phones],
  );
  return new Map(rows.map((r) => [r.phone, r.points]));
}

const balance = async (phone, client = db) => (await balances([phone], client)).get(phone) ?? 0;

module.exports = { balance, balances };
