// Đăng nhập bằng mã email: mã sai 5 lần, mã hết hạn, vé dài bị dùng lại, giới hạn lượt xin mã.
const { test, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { startServer, dbSkip, closeDb } = require('./helpers');
const { createRateLimiter } = require('../src/services/rateLimiter');
const tokens = require('../src/services/tokens');
const emailSender = require('../src/services/emailSender');
const authService = require('../src/services/authService');
const db = require('../src/repositories/db');

after(closeDb);

// Hộp thư giả: giữ mã gửi gần nhất cho từng email.
const inbox = new Map();
const realSend = emailSender.send;
beforeEach(() => {
  emailSender.send = async (email, code) => { inbox.set(email, code); };
  authService.otpIpLimiter.reset();
});
after(() => { emailSender.send = realSend; });

const SENT = { message: 'Nếu email hợp lệ, mã đã được gửi.' };
const newEmail = () => `khach-${randomUUID()}@example.com`;
const wrongCode = (code) => String((Number(code) + 1) % 1_000_000).padStart(6, '0');

async function login(call, email) {
  assert.deepEqual((await call('POST', '/auth/otp', { body: { email } })).body.data, SENT);
  const res = await call('POST', '/auth/otp/verify', { body: { email, code: inbox.get(email) } });
  assert.equal(res.status, 200, JSON.stringify(res.body));
  return res.body.data;
}

test('bộ đếm lượt: 5 lần / 15 phút, lượt bị chặn không tính, qua khung thì có lượt lại', () => {
  let clock = 0;
  const limiter = createRateLimiter({ limit: 5, windowMs: 15 * 60_000, now: () => clock });
  for (let i = 0; i < 5; i++) {
    assert.equal(limiter.hit('1.2.3.4').allowed, true);
    clock += 60_000; // mỗi lần cách 1 phút: 0, 1, 2, 3, 4 phút
  }
  const blocked = limiter.hit('1.2.3.4');
  assert.deepEqual(blocked, { allowed: false, retryAfterSeconds: 10 * 60 }, 'lượt đầu (phút 0) hết hạn ở phút 15');
  assert.equal(limiter.hit('5.6.7.8').allowed, true, 'IP khác đếm riêng');
  clock = 15 * 60_000 + 1;
  assert.equal(limiter.hit('1.2.3.4').allowed, true, 'lượt phút 0 đã ra khỏi khung');
  assert.equal(limiter.hit('1.2.3.4').allowed, false, 'lượt phút 1–4 vẫn còn trong khung');
});

test('mã sai 5 lần: lần thứ 5 hủy mã, mã đúng cũng không dùng được nữa', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const email = newEmail();
  await call('POST', '/auth/otp', { body: { email } });
  const code = inbox.get(email);

  for (let i = 1; i <= 4; i++) {
    const res = await call('POST', '/auth/otp/verify', { body: { email, code: wrongCode(code) } });
    assert.equal(res.status, 400);
    assert.deepEqual(res.body.error, {
      code: 'OTP_WRONG', message: `Mã không đúng, bạn còn ${5 - i} lần thử.`, details: { attempts_left: 5 - i },
    });
  }
  const fifth = await call('POST', '/auth/otp/verify', { body: { email, code: wrongCode(code) } });
  assert.deepEqual([fifth.status, fifth.body.error.code], [429, 'OTP_TOO_MANY_ATTEMPTS']);

  const right = await call('POST', '/auth/otp/verify', { body: { email, code } });
  assert.deepEqual([right.status, right.body.error.code], [429, 'OTP_TOO_MANY_ATTEMPTS'], 'mã đã hủy');
  const { rows } = await db.query('SELECT attempt_count, used_at FROM otp_codes WHERE email = $1', [email]);
  assert.deepEqual(rows, [{ attempt_count: 5, used_at: null }], 'không đăng nhập được, không có khách mới');
  assert.equal((await db.query('SELECT 1 FROM users WHERE email = $1', [email])).rows.length, 0);

  // Xin mã mới thì đăng nhập lại được.
  const session = await login(call, email);
  assert.equal(session.user.email, email);
});

test('mã hết hạn (quá 5 phút): OTP_EXPIRED, kể cả mã đúng', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const email = newEmail();
  await call('POST', '/auth/otp', { body: { email } });
  const { rows } = await db.query('SELECT expires_at - created_at AS ttl FROM otp_codes WHERE email = $1', [email]);
  assert.equal(rows[0].ttl.minutes, 5, 'mã sống 5 phút');

  await db.query("UPDATE otp_codes SET expires_at = now() - interval '1 second' WHERE email = $1", [email]);
  const res = await call('POST', '/auth/otp/verify', { body: { email, code: inbox.get(email) } });
  assert.deepEqual([res.status, res.body.error.code], [400, 'OTP_EXPIRED']);
  assert.equal(res.body.error.message, 'Mã đã hết hạn, bạn bấm gửi lại mã nhé.');
});

test('vé dài bị dùng lại sau khi đã đổi: thu hồi mọi phiên của người đó', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const email = newEmail();
  const phone = await login(call, email); // phiên 1
  const tablet = await login(call, email); // phiên 2, cùng người

  const renewed = await call('POST', '/auth/refresh', { body: { refresh_token: phone.refresh_token } });
  assert.equal(renewed.status, 200);
  const newPhone = renewed.body.data.refresh_token;

  // Ai đó dùng lại vé dài cũ (đã thu hồi khi đổi) → 401, và mọi phiên bị thu hồi.
  const replay = await call('POST', '/auth/refresh', { body: { refresh_token: phone.refresh_token } });
  assert.deepEqual([replay.status, replay.body.error.code], [401, 'REFRESH_INVALID']);
  for (const token of [newPhone, tablet.refresh_token]) {
    const res = await call('POST', '/auth/refresh', { body: { refresh_token: token } });
    assert.deepEqual([res.status, res.body.error.code], [401, 'REFRESH_INVALID'], 'phiên khác cũng bị thu hồi');
  }
  const { rows } = await db.query(
    'SELECT count(*)::int AS total, count(revoked_at)::int AS revoked FROM refresh_tokens WHERE user_id = $1',
    [phone.user.id],
  );
  assert.deepEqual(rows[0], { total: 3, revoked: 3 });

  // Đăng nhập lại bằng mã vẫn được (tài khoản không bị khóa).
  assert.equal((await login(call, email)).user.id, phone.user.id);
});

test('đăng xuất rồi dùng lại vé dài đó cũng bị coi là dùng lại', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const email = newEmail();
  const a = await login(call, email);
  const b = await login(call, email);
  assert.deepEqual((await call('POST', '/auth/logout', { body: { refresh_token: a.refresh_token } })).body, { data: { logged_out: true } });
  assert.equal((await call('POST', '/auth/refresh', { body: { refresh_token: a.refresh_token } })).status, 401);
  assert.equal((await call('POST', '/auth/refresh', { body: { refresh_token: b.refresh_token } })).status, 401);
});

test('xin mã: mỗi email tối đa 5 lần / 15 phút → 429 câu tiếng Việt', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const email = newEmail();
  for (let i = 0; i < 5; i++) {
    assert.deepEqual((await call('POST', '/auth/otp', { body: { email } })).body.data, SENT);
  }
  authService.otpIpLimiter.reset(); // để chắc lần 6 bị chặn vì email, không phải vì IP
  const sixth = await call('POST', '/auth/otp', { body: { email: email.toUpperCase() } });
  assert.equal(sixth.status, 429);
  assert.equal(sixth.body.error.code, 'OTP_RATE_LIMITED');
  assert.match(sixth.body.error.message, /^Bạn đã xin mã quá 5 lần trong 15 phút, thử lại sau \d+ phút nhé\.$/);
  assert.ok(sixth.body.error.details.retry_after_seconds > 14 * 60);
  const { rows } = await db.query('SELECT count(*)::int AS n FROM otp_codes WHERE email = $1', [email]);
  assert.equal(rows[0].n, 5, 'lần bị chặn không tạo mã');

  // Email khác từ IP khác (đã reset) vẫn xin được.
  assert.equal((await call('POST', '/auth/otp', { body: { email: newEmail() } })).status, 200);
});

test('xin mã: mỗi IP tối đa 5 lần / 15 phút, kể cả email khác nhau hay sai định dạng', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  for (const email of [newEmail(), newEmail(), 'email-sai', newEmail(), newEmail()]) {
    assert.deepEqual((await call('POST', '/auth/otp', { body: { email } })).body.data, SENT);
  }
  const email = newEmail();
  const sixth = await call('POST', '/auth/otp', { body: { email } });
  assert.deepEqual([sixth.status, sixth.body.error.code], [429, 'OTP_RATE_LIMITED']);
  assert.match(sixth.body.error.message, /thử lại sau 15 phút nhé\.$/);
  assert.equal(inbox.has(email), false, 'bị chặn thì không gửi');
});

test('sổ chỉ giữ bản băm: không có mã 6 số hay vé dài nguyên bản', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const email = newEmail();
  const session = await login(call, email);
  const code = inbox.get(email);
  const otp = await db.query('SELECT code_hash FROM otp_codes WHERE email = $1', [email]);
  assert.equal(otp.rows[0].code_hash, tokens.hashOtp(email, code));
  assert.match(otp.rows[0].code_hash, /^[0-9a-f]{64}$/);
  assert.ok(!otp.rows[0].code_hash.includes(code));
  const rt = await db.query('SELECT token_hash FROM refresh_tokens WHERE user_id = $1', [session.user.id]);
  assert.deepEqual(rt.rows, [{ token_hash: tokens.hashRefreshToken(session.refresh_token) }]);
  assert.notEqual(rt.rows[0].token_hash, session.refresh_token);
});
