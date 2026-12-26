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
       HAVING count(*) FILTER (WHERE o.status <> 'cancelled') > 0),
     -- Tên chủ quán đặt được ưu tiên hơn tên khách ghi trên đơn.
     d AS (SELECT c.phone, coalesce(k.name, c.name) AS name, k.note, c.orders, c.spent, c.last_at, c.debt
             FROM c LEFT JOIN pos_customers k ON k.phone = c.phone)
     SELECT * FROM d WHERE phone ILIKE $1 OR name ILIKE $1 OR note ILIKE $1
      ORDER BY CASE $2 WHEN 'spent' THEN spent WHEN 'debt' THEN debt ELSE 0 END DESC, last_at DESC
      LIMIT 200`,
    [pattern, sort],
  );
  return rows.map((r) => ({ ...r, last_at: toVnIso(r.last_at) }));
}

async function exists(client, phone) {
  return (await client.query('SELECT 1 FROM pos_orders WHERE customer_phone = $1 LIMIT 1', [phone])).rowCount > 0;
}

async function profile(client, phone) {
  return (await client.query('SELECT name, note FROM pos_customers WHERE phone = $1 FOR UPDATE', [phone])).rows[0];
}

async function saveProfile(client, phone, { name, note }) {
  await client.query(
    `INSERT INTO pos_customers (phone, name, note) VALUES ($1, $2, $3)
     ON CONFLICT (shop_id, phone) DO UPDATE SET name = $2, note = $3, updated_at = now()`,
    [phone, name, note],
  );
}

module.exports = { list, exists, profile, saveProfile };
