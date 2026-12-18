// Đọc ghi bảng users.
const db = require('./db');

// Tài khoản còn hoạt động (chưa xóa).
async function findActiveById(id, client = db) {
  const { rows } = await client.query('SELECT id, role FROM users WHERE id = $1 AND deleted_at IS NULL', [id]);
  return rows[0] || null;
}

// Khóa dòng của khách trong giao dịch: hai lần đặt cùng lúc của một khách phải xếp hàng
// (mã yêu cầu, lượt voucher theo khách, số điểm).
async function lockById(client, id) {
  const { rows } = await client.query('SELECT id FROM users WHERE id = $1 AND deleted_at IS NULL FOR UPDATE', [id]);
  return rows[0] || null;
}

module.exports = { findActiveById, lockById };
