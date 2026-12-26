// Tìm quán và tư cách thành viên. Đây là những câu duy nhất được nhìn xuyên quán.
const db = require('./db');

async function findBySlug(slug) {
  return (await db.system('SELECT id, slug FROM shops WHERE slug = $1', [slug])).rows[0] || null;
}

async function membershipsOf(userId) {
  return (await db.system('SELECT shop_id, role FROM shop_members WHERE user_id = $1', [userId])).rows;
}

const PROFILE = 'name, slug, address, phone, logo_url, color';

// Quán đang chọn.
async function profile(shopId, client = db) {
  return (await client.query(`SELECT ${PROFILE}, owner_name, plan FROM shops WHERE id = $1`, [shopId])).rows[0];
}

async function updateProfile(client, shopId, s) {
  return (await client.query(
    `UPDATE shops SET name = $2, address = $3, phone = $4, logo_url = $5, color = $6 WHERE id = $1
     RETURNING ${PROFILE}, owner_name, plan`,
    [shopId, s.name, s.address, s.phone, s.logo_url, s.color])).rows[0];
}

// Phần công khai để dựng trang của quán.
async function publicBySlug(slug) {
  return (await db.system("SELECT name, slug, color FROM shops WHERE slug = $1 AND status = 'active'", [slug])).rows[0] || null;
}

async function statusOf(shopId) {
  return (await db.system('SELECT status FROM shops WHERE id = $1', [shopId])).rows[0]?.status;
}

module.exports = { statusOf, publicBySlug, findBySlug, membershipsOf, profile, updateProfile };
