// Việc 1–6 — đăng nhập bằng mã email, vé ngắn / vé dài, phân quyền, xóa tài khoản (ADR 0003).
const { test, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const jwt = require('jsonwebtoken');
const { startServer, dbSkip, closeDb, newCustomer, cart, auth } = require('./helpers');
const tokens = require('../src/services/tokens');
const emailSender = require('../src/services/emailSender');
const db = require('../src/repositories/db');

after(closeDb);

// Chặn gửi email: giữ mã gửi gần nhất cho từng email để test nhập vào.
const inbox = new Map();
const realSend = emailSender.send;
beforeEach(() => {
  emailSender.send = async (email, code) => { inbox.set(email, code); };
});
after(() => { emailSender.send = realSend; });

const newEmail = () => `khach-${randomUUID()}@example.com`;
const wrongCode = (code) => String((Number(code) + 1) % 1_000_000).padStart(6, '0');

async function login(call, email) {
  assert.equal((await call('POST', '/auth/otp', { body: { email } })).status, 200);
  const res = await call('POST', '/auth/otp/verify', { body: { email, code: inbox.get(email) } });
  assert.equal(res.status, 200, JSON.stringify(res.body));
  return res.body.data;
}

test('vé ngắn: ký rồi kiểm được; sửa vé, hết hạn, khóa khác, alg none đều bị từ chối', () => {
  const { token, expiresAt } = tokens.signAccessToken({ id: 7, role: 'customer' });
  assert.equal(tokens.verifyAccessToken(token), 7);
  assert.ok(Math.abs(expiresAt - Date.now() - 15 * 60_000) < 5_000, 'sống 15 phút');

  const [h, p, sig] = token.split('.');
  const otherPayload = Buffer.from(JSON.stringify({ ...jwt.decode(token), sub: '1' })).toString('base64url');
  assert.equal(tokens.verifyAccessToken(`${h}.${otherPayload}.${sig}`), null);

  const old = tokens.signAccessToken({ id: 7, role: 'customer' }, new Date(Date.now() - 16 * 60_000));
  assert.equal(tokens.verifyAccessToken(old.token), null);

  const foreign = jwt.sign({ sub: '7' }, 'khoa-cua-nguoi-khac-0123456789abcdef', { issuer: 'caphego-api', expiresIn: 60 });
  assert.equal(tokens.verifyAccessToken(foreign), null);

  const none = `${Buffer.from('{"alg":"none","typ":"JWT"}').toString('base64url')}.${p}.`;
  assert.equal(tokens.verifyAccessToken(none), null);
});

test('mã 6 số: luôn đủ 6 chữ số; bản xáo gắn với email', () => {
  for (let i = 0; i < 200; i++) assert.match(tokens.newOtpCode(), /^\d{6}$/);
  assert.equal(tokens.hashOtp('A@x.vn', '012345'), tokens.hashOtp('a@x.vn', '012345'));
  assert.notEqual(tokens.hashOtp('a@x.vn', '012345'), tokens.hashOtp('b@x.vn', '012345'));
});

test('đăng nhập đủ vòng: gửi mã → sai → đúng → /me → đổi vé → đăng xuất', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const email = newEmail();

  const sent = await call('POST', '/auth/otp', { body: { email: `  ${email.toUpperCase()} ` } });
  assert.deepEqual(sent, { status: 200, body: { data: { sent: true, resend_after_seconds: 60 } } });
  const soon = await call('POST', '/auth/otp', { body: { email } });
  assert.equal(soon.status, 429);
  assert.equal(soon.body.error.code, 'OTP_TOO_SOON');
  assert.ok(soon.body.error.details.retry_after_seconds > 0);

  const code = inbox.get(email);
  const wrong = await call('POST', '/auth/otp/verify', { body: { email, code: wrongCode(code) } });
  assert.equal(wrong.status, 400);
  assert.deepEqual([wrong.body.error.code, wrong.body.error.details], ['OTP_WRONG', { attempts_left: 4 }]);

  const ok = await call('POST', '/auth/otp/verify', { body: { email, code } });
  assert.equal(ok.status, 200);
  const { access_token, access_expires_at, refresh_token, user } = ok.body.data;
  assert.ok(access_token && refresh_token);
  assert.match(access_expires_at, /\+07:00$/);
  assert.deepEqual([user.email, user.role], [email, 'customer']);

  const reused = await call('POST', '/auth/otp/verify', { body: { email, code } });
  assert.equal(reused.body.error.code, 'OTP_EXPIRED', 'mã đã dùng không dùng lại được');

  const me = await call('GET', '/me', { headers: { authorization: `Bearer ${access_token}` } });
  assert.deepEqual(me.body.data, user);

  const { rows } = await db.query('SELECT token_hash FROM refresh_tokens WHERE user_id = $1', [user.id]);
  assert.deepEqual(rows, [{ token_hash: tokens.hashRefreshToken(refresh_token) }], 'sổ chỉ giữ bản xáo');

  const renewed = await call('POST', '/auth/refresh', { body: { refresh_token } });
  assert.equal(renewed.status, 200);
  assert.notEqual(renewed.body.data.refresh_token, refresh_token);
  const old = await call('POST', '/auth/refresh', { body: { refresh_token } });
  assert.deepEqual([old.status, old.body.error.code], [401, 'REFRESH_INVALID']);

  const newRefresh = renewed.body.data.refresh_token;
  assert.deepEqual((await call('POST', '/auth/logout', { body: { refresh_token: newRefresh } })).body, { data: { logged_out: true } });
  assert.deepEqual((await call('POST', '/auth/logout', { body: { refresh_token: newRefresh } })).body, { data: { logged_out: true } });
  assert.equal((await call('POST', '/auth/refresh', { body: { refresh_token: newRefresh } })).status, 401);
});

test('mã: sai đủ 5 lần thì khóa mã; hết hạn thì OTP_EXPIRED', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const email = newEmail();
  await call('POST', '/auth/otp', { body: { email } });
  const code = inbox.get(email);
  for (let i = 1; i <= 4; i++) {
    const res = await call('POST', '/auth/otp/verify', { body: { email, code: wrongCode(code) } });
    assert.equal(res.body.error.details.attempts_left, 5 - i);
  }
  const fifth = await call('POST', '/auth/otp/verify', { body: { email, code: wrongCode(code) } });
  assert.deepEqual([fifth.status, fifth.body.error.code], [429, 'OTP_TOO_MANY_ATTEMPTS']);
  const right = await call('POST', '/auth/otp/verify', { body: { email, code } });
  assert.equal(right.body.error.code, 'OTP_TOO_MANY_ATTEMPTS', 'mã đúng cũng không cứu được mã đã khóa');

  const email2 = newEmail();
  await call('POST', '/auth/otp', { body: { email: email2 } });
  await db.query("UPDATE otp_codes SET expires_at = now() - interval '1 second' WHERE email = $1", [email2]);
  const expired = await call('POST', '/auth/otp/verify', { body: { email: email2, code: inbox.get(email2) } });
  assert.deepEqual([expired.status, expired.body.error.code], [400, 'OTP_EXPIRED']);
});

test('gửi email lỗi → 502, không lưu mã, gửi lại được ngay', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const email = newEmail();
  emailSender.send = async () => { throw new Error('giả lỗi hãng email'); };
  const errLog = console.error;
  console.error = () => {};
  t.after(() => { console.error = errLog; });
  const res = await call('POST', '/auth/otp', { body: { email } });
  assert.deepEqual([res.status, res.body.error.code], [502, 'EMAIL_SEND_FAILED']);
  const { rows } = await db.query('SELECT count(*) AS n FROM otp_codes WHERE email = $1', [email]);
  assert.equal(rows[0].n, 0);
  emailSender.send = async (e, c) => { inbox.set(e, c); };
  assert.equal((await call('POST', '/auth/otp', { body: { email } })).status, 200);
});

test('dữ liệu gửi lên sai', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  for (const email of ['', 'khong-co-a-cong', 'a@b', 42, undefined]) {
    const res = await call('POST', '/auth/otp', { body: { email } });
    assert.deepEqual([res.status, res.body.error.code], [400, 'EMAIL_INVALID'], String(email));
  }
  const num = await call('POST', '/auth/otp/verify', { body: { email: newEmail(), code: 123456 } });
  assert.equal(num.body.error.code, 'VALIDATION_FAILED');
  assert.equal((await call('POST', '/auth/otp', { body: { email: newEmail(), role: 'owner' } })).body.error.code, 'VALIDATION_FAILED');
  assert.equal((await call('POST', '/auth/refresh', { body: {} })).body.error.code, 'VALIDATION_FAILED');
});

test('Bearer: thiếu, sai, hết hạn → 401; nhân viên đăng nhập bằng mã ra đúng vai trò', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const expect401 = async (headers) => {
    const res = await call('GET', '/me', { headers });
    assert.deepEqual([res.status, res.body.error.code], [401, 'UNAUTHENTICATED']);
  };
  await expect401({});
  await expect401({ authorization: 'Bearer abc.def.ghi' });
  await expect401({ authorization: 'Basic dXNlcjpwYXNz' });
  const old = tokens.signAccessToken({ id: 3, role: 'customer' }, new Date(Date.now() - 16 * 60_000));
  await expect401({ authorization: `Bearer ${old.token}` });

  const staffId = await newCustomer(0, 'staff');
  const { rows } = await db.query('SELECT email FROM users WHERE id = $1', [staffId]);
  const session = await login(call, rows[0].email);
  assert.deepEqual([session.user.id, session.user.role], [staffId, 'staff']);
});

test('phân quyền: khách không giao đơn / đổi trạng thái; nhân viên không đặt / hủy đơn', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const customer = await newCustomer();
  const staff = await newCustomer(0, 'staff');
  const owner = await newCustomer(0, 'owner');
  const placed = await call('POST', '/orders', { body: cart(), headers: auth(customer) });
  assert.equal(placed.status, 201);
  const code = placed.body.data.order_code;
  const forbidden = async (method, path, id, body) => {
    const res = await call(method, path, { body, headers: auth(id) });
    assert.deepEqual([res.status, res.body.error.code], [403, 'FORBIDDEN'], `${method} ${path}`);
  };
  await forbidden('POST', `/orders/${code}/pickup`, customer);
  await forbidden('POST', `/orders/${code}/status`, customer, { status: 'preparing' });
  await forbidden('POST', '/orders', staff, cart());
  await forbidden('POST', '/orders/quote', staff, { items: cart().items });
  await forbidden('GET', '/orders', staff);
  await forbidden('POST', `/orders/${code}/cancel`, staff);
  await forbidden('DELETE', '/me', staff);
  // Chủ quán làm được việc của nhân viên; nhân viên xem được mọi đơn.
  assert.equal((await call('POST', `/orders/${code}/status`, { body: { status: 'preparing' }, headers: auth(owner) })).status, 200);
  assert.equal((await call('GET', `/orders/${code}`, { headers: auth(staff) })).status, 200);
  // Không cần đăng nhập: thực đơn.
  assert.equal((await call('GET', '/menu')).status, 200);
});

test('xóa tài khoản: hủy mọi vé, vé ngắn cũ cũng 401, đăng nhập lại là tài khoản mới', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const email = newEmail();
  const first = await login(call, email);
  const bearer = { authorization: `Bearer ${first.access_token}` };
  assert.equal((await call('POST', '/orders', { body: cart(), headers: bearer })).status, 201);

  const del = await call('DELETE', '/me', { headers: bearer });
  assert.deepEqual(del, { status: 200, body: { data: { deleted: true } } });
  assert.equal((await call('GET', '/me', { headers: bearer })).status, 401, 'vé ngắn chưa hết hạn vẫn bị chặn');
  assert.equal((await call('POST', '/auth/refresh', { body: { refresh_token: first.refresh_token } })).status, 401);
  const { rows } = await db.query('SELECT email, deleted_at IS NOT NULL AS deleted FROM users WHERE id = $1', [first.user.id]);
  assert.deepEqual(rows, [{ email: null, deleted: true }]);

  await db.query("UPDATE otp_codes SET created_at = now() - interval '2 minutes' WHERE email = $1", [email]);
  const again = await login(call, email);
  assert.notEqual(again.user.id, first.user.id);
  const orders = await call('GET', '/orders', { headers: { authorization: `Bearer ${again.access_token}` } });
  assert.deepEqual(orders.body.data, [], 'không thấy dữ liệu cũ (UC02)');
  assert.equal(orders.body.meta.total, 0);
});
