// Đọc ghi bảng push_tokens (mã điện thoại nhận thông báo đẩy, migration 003).
const db = require('./db');

// Đăng ký (hoặc làm mới) mã. Mã đã thuộc người khác thì chuyển sang người này: một điện thoại chỉ của một người.
async function upsert({ userId, platform, token }) {
  await db.query(
    `INSERT INTO push_tokens (user_id, platform, token) VALUES ($1, $2, $3)
     ON CONFLICT (token) DO UPDATE SET user_id = EXCLUDED.user_id, platform = EXCLUDED.platform, last_seen_at = now()`,
    [userId, platform, token],
  );
}

// Xóa mã của chính người này (mã của người khác thì không đụng).
async function removeForUser(userId, token) {
  await db.query('DELETE FROM push_tokens WHERE user_id = $1 AND token = $2', [userId, token]);
}

async function listTokensForUser(userId) {
  const { rows } = await db.query('SELECT token FROM push_tokens WHERE user_id = $1 ORDER BY id', [userId]);
  return rows.map((r) => r.token);
}

// Firebase báo mã không còn dùng được → bỏ khỏi danh sách.
async function removeTokens(tokens) {
  if (tokens.length === 0) return;
  await db.query('DELETE FROM push_tokens WHERE token = ANY($1::text[])', [tokens]);
}

async function deleteAllForUser(client, userId) {
  await client.query('DELETE FROM push_tokens WHERE user_id = $1', [userId]);
}

module.exports = { upsert, removeForUser, listTokensForUser, removeTokens, deleteAllForUser };
