// Đọc ghi bảng refresh_tokens (vé dài 30 ngày). Chỉ lưu bản đã xáo (token_hash), không lưu vé gốc.
async function insert(client, { userId, tokenHash, days }) {
  const { rows } = await client.query(
    `INSERT INTO refresh_tokens (user_id, token_hash, expires_at)
     VALUES ($1, $2, now() + make_interval(days => $3))
     RETURNING expires_at`,
    [userId, tokenHash, days],
  );
  return rows[0].expires_at;
}

// Vé kèm tài khoản; khóa dòng vé để hai lần đổi vé cùng lúc không cùng thành công.
async function findForUpdate(client, tokenHash) {
  const { rows } = await client.query(
    `SELECT rt.id, rt.user_id, rt.expires_at, rt.revoked_at, u.email, u.role, u.deleted_at
       FROM refresh_tokens rt
       JOIN users u ON u.id = rt.user_id
      WHERE rt.token_hash = $1
      FOR UPDATE OF rt`,
    [tokenHash],
  );
  return rows[0] || null;
}

async function revoke(client, id) {
  await client.query('UPDATE refresh_tokens SET revoked_at = now() WHERE id = $1 AND revoked_at IS NULL', [id]);
}

async function revokeAllForUser(client, userId) {
  await client.query('UPDATE refresh_tokens SET revoked_at = now() WHERE user_id = $1 AND revoked_at IS NULL', [
    userId,
  ]);
}

module.exports = { insert, findForUpdate, revoke, revokeAllForUser };
