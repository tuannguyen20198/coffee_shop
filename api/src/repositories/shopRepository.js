// Tìm quán và tư cách thành viên. Đây là những câu duy nhất được nhìn xuyên quán.
const db = require('./db');

async function findBySlug(slug) {
  return (await db.system('SELECT id, slug FROM shops WHERE slug = $1', [slug])).rows[0] || null;
}

async function membershipsOf(userId) {
  return (await db.system('SELECT shop_id, role FROM shop_members WHERE user_id = $1', [userId])).rows;
}

module.exports = { findBySlug, membershipsOf };
