// Dữ liệu cho quản trị nền tảng: nhìn xuyên quán, chỉ thông tin quán, tài khoản và tiền gói.
// Không đọc đơn hàng, khách hay doanh thu của quán.
const db = require('./db');

const rows = async (text, params) => (await db.system(text, params)).rows;
const one = async (text, params) => (await rows(text, params))[0];
const TODAY = "(now() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date";

const overview = () => one(`SELECT
  (SELECT count(*) FROM shops) AS shops,
  (SELECT count(*) FROM shops WHERE status = 'locked') AS locked_shops,
  (SELECT count(*) FROM shops WHERE plan <> 'free' AND (paid_until IS NULL OR paid_until >= ${TODAY})) AS paid_shops,
  (SELECT count(*) FROM shops WHERE plan <> 'free' AND paid_until < ${TODAY}) AS expired_shops,
  (SELECT count(*) FROM users WHERE deleted_at IS NULL) AS users,
  (SELECT count(*) FROM support_requests WHERE status = 'open') AS open_support,
  (SELECT coalesce(sum(amount), 0)::bigint FROM subscription_payments) AS revenue_total,
  (SELECT coalesce(sum(amount), 0)::bigint FROM subscription_payments
    WHERE date_trunc('month', created_at AT TIME ZONE 'Asia/Ho_Chi_Minh') = date_trunc('month', now() AT TIME ZONE 'Asia/Ho_Chi_Minh')) AS revenue_month`);

const SHOP = `s.id, s.name, s.slug, s.owner_name, s.phone, s.address, s.plan, s.status,
  to_char(s.paid_until, 'YYYY-MM-DD') AS paid_until, s.created_at,
  (SELECT string_agg(u.email, ', ') FROM shop_members m JOIN users u ON u.id = m.user_id
    WHERE m.shop_id = s.id AND m.role = 'owner') AS owner_email`;
const shops = (like) => rows(
  `SELECT ${SHOP} FROM shops s WHERE s.name ILIKE $1 OR s.slug ILIKE $1 OR s.phone ILIKE $1 ORDER BY s.id LIMIT 200`, [like]);
const shop = (id) => one(`SELECT ${SHOP} FROM shops s WHERE s.id = $1`, [id]);

const users = (like) => rows(
  `SELECT u.id, u.email, u.is_super_admin, u.blocked_at IS NOT NULL AS blocked,
          (SELECT string_agg(s.name || ' (' || m.role || ')', ', ') FROM shop_members m JOIN shops s ON s.id = m.shop_id
            WHERE m.user_id = u.id) AS shops
     FROM users u WHERE u.deleted_at IS NULL AND u.email ILIKE $1 ORDER BY u.id DESC LIMIT 200`, [like]);

const plans = () => rows('SELECT code, name, price, description FROM plans ORDER BY price NULLS LAST, code DESC');
const payments = () => rows(
  `SELECT p.id, s.name AS shop_name, p.plan, p.months, p.amount, to_char(p.paid_until, 'YYYY-MM-DD') AS paid_until, p.note, p.created_at
     FROM subscription_payments p JOIN shops s ON s.id = p.shop_id ORDER BY p.id DESC LIMIT 200`);
const support = () => rows(
  `SELECT r.id, s.name AS shop_name, u.email, r.message, r.reply, r.status, r.created_at
     FROM support_requests r JOIN shops s ON s.id = r.shop_id JOIN users u ON u.id = r.user_id
    ORDER BY r.status = 'closed', r.id DESC LIMIT 200`);
const announcements = () => rows('SELECT id, message, is_active, created_at FROM announcements ORDER BY id DESC LIMIT 100');
const log = () => rows(
  `SELECT l.id, u.email, l.message, l.created_at FROM platform_log l JOIN users u ON u.id = l.admin_id ORDER BY l.id DESC LIMIT 200`);

// Việc ghi: luôn kèm một dòng nhật ký trong cùng giao dịch.
const logged = (adminId, work) => db.systemTransaction(async (client) => {
  const result = await work(client);
  if (result) await client.query('INSERT INTO platform_log (admin_id, message) VALUES ($1, $2)', [adminId, result.message]);
  return result?.row;
});

module.exports = { TODAY, overview, shops, shop, users, plans, payments, support, announcements, log, logged };
