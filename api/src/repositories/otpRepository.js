// Đọc ghi bảng otp_codes (mã 6 số gửi qua email). Chỉ lưu bản đã xáo (code_hash), không lưu mã gốc.


// Khóa theo email tới hết giao dịch: hai lần gửi mã / nhập mã cùng lúc cho một email phải xếp hàng.
async function lockEmail(client, email) {
  await client.query("SELECT pg_advisory_xact_lock(hashtext('otp:' || lower($1)))", [email]);
}

// Mã mới nhất của email (dù đã dùng hay chưa) — để biết lần gửi trước cách đây bao lâu.
async function findLatest(client, email) {
  const { rows } = await client.query(
    `SELECT id, code_hash, expires_at, attempt_count, used_at, created_at
       FROM otp_codes WHERE lower(email) = lower($1)
      ORDER BY created_at DESC, id DESC LIMIT 1`,
    [email],
  );
  return rows[0] || null;
}

async function insert(client, { email, codeHash, ttlSeconds }) {
  await client.query(
    `INSERT INTO otp_codes (email, code_hash, expires_at)
     VALUES ($1, $2, now() + make_interval(secs => $3))`,
    [email, codeHash, ttlSeconds],
  );
}

async function addAttempt(client, id) {
  const { rows } = await client.query(
    'UPDATE otp_codes SET attempt_count = attempt_count + 1 WHERE id = $1 RETURNING attempt_count',
    [id],
  );
  return rows[0].attempt_count;
}

async function markUsed(client, id) {
  await client.query('UPDATE otp_codes SET used_at = now() WHERE id = $1', [id]);
}

module.exports = { lockEmail, findLatest, insert, addAttempt, markUsed };
