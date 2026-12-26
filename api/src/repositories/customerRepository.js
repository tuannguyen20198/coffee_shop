// Khách hàng gom theo số điện thoại trên đơn: đã mua bao nhiêu, còn nợ, điểm.
const db = require('./db');
const { toVnIso } = require('../services/time');

// sort: recent (mới mua) | spent (mua nhiều) | debt (còn nợ). Tối đa 200 người.
async function list(text, sort) {
  // Ký tự % và _ người dùng gõ là chữ thường.
  const pattern = `%${text.replace(/[\\%_]/g, '\\$&')}%`;
  const { rows } = await db.query(
    `WITH c AS (
       SELECT o.customer_phone AS phone,
              (array_agg(o.customer_name ORDER BY o.id DESC) FILTER (WHERE o.customer_name IS NOT NULL))[1] AS name,
              (count(*) FILTER (WHERE o.status = 'paid'))::int AS orders,
              coalesce(sum(o.total) FILTER (WHERE o.status = 'paid'), 0)::int AS spent,
              max(o.created_at) FILTER (WHERE o.status <> 'cancelled') AS last_at,
              (coalesce(sum(o.total) FILTER (WHERE o.payment_method = 'debt' AND o.status <> 'cancelled'), 0)
                - coalesce((SELECT sum(amount) FROM pos_debt_payments d WHERE d.phone = o.customer_phone), 0))::int AS debt
         FROM pos_orders o WHERE o.customer_phone IS NOT NULL
        GROUP BY o.customer_phone
       HAVING count(*) FILTER (WHERE o.status <> 'cancelled') > 0)
     SELECT * FROM c WHERE phone ILIKE $1 OR name ILIKE $1
      ORDER BY CASE $2 WHEN 'spent' THEN spent WHEN 'debt' THEN debt ELSE 0 END DESC, last_at DESC
      LIMIT 200`,
    [pattern, sort],
  );
  return rows.map((r) => ({ ...r, last_at: toVnIso(r.last_at) }));
}

module.exports = { list };
