// Đọc ghi bảng users.
const db = require('./db');

// Tài khoản còn hoạt động (chưa xóa).
async function findActiveById(id, client = db) {
  const { rows } = await client.query('SELECT id, email, role, is_super_admin FROM users WHERE id = $1 AND deleted_at IS NULL AND blocked_at IS NULL', [id]);
  return rows[0] || null;
}

// Khóa dòng của khách trong giao dịch: hai lần đặt cùng lúc của một khách phải xếp hàng
// (mã yêu cầu, lượt voucher theo khách, số điểm).
async function lockById(client, id) {
  const { rows } = await client.query('SELECT id FROM users WHERE id = $1 AND deleted_at IS NULL FOR UPDATE', [id]);
  return rows[0] || null;
}

async function findActiveByEmail(client, email) {
  const { rows } = await client.query(
    'SELECT id, email, role, blocked_at FROM users WHERE lower(email) = lower($1) AND deleted_at IS NULL',
    [email],
  );
  return rows[0] || null;
}

// Email chưa có tài khoản → tạo khách mới. Nhân viên, chủ quán do quán tạo sẵn (ADR 0003).
async function createCustomer(client, email) {
  const { rows } = await client.query(
    "INSERT INTO users (email, role) VALUES ($1, 'customer') RETURNING id, email, role",
    [email],
  );
  return rows[0];
}

// Xóa tài khoản (UC02) [ĐOÁN, docs/erd.md]: giữ dòng cho báo cáo, xóa trắng email, ghi giờ xóa.
async function softDelete(client, id) {
  await client.query('UPDATE users SET email = NULL, deleted_at = now() WHERE id = $1 AND deleted_at IS NULL', [id]);
}

module.exports = { findActiveById, lockById, findActiveByEmail, createCustomer, softDelete };
