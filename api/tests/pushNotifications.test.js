// Thông báo đẩy (docs/api.md mục "Thông báo đẩy"): việc 25, 26 và gửi khi đơn sẵn sàng.
// Phần gửi luôn là bộ giả (pushService.setTransport): không gọi Firebase thật, không cần khóa.
const { test, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const pushService = require('../src/services/pushService');
const db = require('../src/repositories/db');
const { startServer, dbSkip, closeDb, newCustomer, cart, auth } = require('./helpers');

after(closeDb);

// Bộ gửi giả: ghi lại mọi lần gửi; `fail` = mã lỗi Firebase trả cho từng mã điện thoại.
function fakeTransport(fail = {}) {
  const sent = [];
  const send = async ({ tokens, title, body, data }) => {
    sent.push({ tokens: [...tokens], title, body, data });
    return tokens.map((token) => (fail[token] ? { token, ok: false, errorCode: fail[token] } : { token, ok: true }));
  };
  return { send, sent };
}

beforeEach(() => pushService.setTransport(null));
after(() => pushService.setTransport(null));

const fcmToken = (who) => `${who}-${randomUUID()}:APA91b_${randomUUID().replaceAll('-', '_')}`;

async function tokensOf(userId) {
  const { rows } = await db.query('SELECT token, platform FROM push_tokens WHERE user_id = $1 ORDER BY id', [userId]);
  return rows;
}

// Khách đặt một đơn tiền mặt, trả mã đơn.
async function placeOrder(call, customerId) {
  const res = await call('POST', '/orders', { body: cart(), headers: auth(customerId) });
  assert.equal(res.status, 201, JSON.stringify(res.body));
  return res.body.data.order_code;
}

// ---------- Không cần database ----------

test('nội dung thông báo: "Đơn <mã> của bạn đã sẵn sàng", kèm mã đơn để app mở đúng đơn', () => {
  assert.deepEqual(pushService.orderReadyMessage('CPG-0042'), {
    title: 'CàPhê Go',
    body: 'Đơn CPG-0042 của bạn đã sẵn sàng',
    data: { type: 'order_ready', order_code: 'CPG-0042' },
  });
});

test('mã hỏng (chưa đăng ký / sai dạng) thì xóa; lỗi tạm thời (mạng, Firebase bận) thì giữ', () => {
  assert.deepEqual(
    pushService.staleTokens([
      { token: 'a', ok: true },
      { token: 'b', ok: false, errorCode: 'messaging/registration-token-not-registered' },
      { token: 'c', ok: false, errorCode: 'messaging/invalid-registration-token' },
      { token: 'd', ok: false, errorCode: 'messaging/internal-error' },
      { token: 'e', ok: false, errorCode: 'messaging/server-unavailable' },
    ]),
    ['b', 'c'],
  );
});

test('chưa đặt FIREBASE_KEY_PATH và không có bộ giả: bỏ qua, không gửi, không lỗi', async () => {
  // config.firebaseKeyPath là null khi test (không nạp api/.env).
  assert.deepEqual(await pushService.sendToUser(1, pushService.orderReadyMessage('CPG-0001')), {
    sent: 0,
    removed: 0,
    skipped: 'no_firebase_key',
  });
});

test('việc 25, 26 cần đăng nhập: thiếu vé → 401 theo khuôn lỗi chung', async (t) => {
  const call = await startServer(t);
  for (const [method, path, body] of [
    ['PUT', '/me/push-tokens', { token: 'abc', platform: 'android' }],
    ['DELETE', '/me/push-tokens/abc', undefined],
  ]) {
    const res = await call(method, path, { body });
    assert.equal(res.status, 401, `${method} ${path}`);
    assert.equal(res.body.error.code, 'UNAUTHENTICATED');
    assert.equal(typeof res.body.error.message, 'string');
  }
});

// ---------- Cần database (DATABASE_URL trỏ vào database thử đã chạy migration 003) ----------

test('việc 25: khách đăng ký mã; gửi lại cùng mã vẫn 200, không nhân đôi', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer();
  const token = fcmToken('lan');
  for (let i = 0; i < 2; i++) {
    const res = await call('PUT', '/me/push-tokens', { body: { token, platform: 'android' }, headers: auth(lan) });
    assert.equal(res.status, 200, JSON.stringify(res.body));
    assert.deepEqual(res.body, { data: { registered: true } });
  }
  assert.deepEqual(await tokensOf(lan), [{ token, platform: 'android' }]);
});

test('việc 25: dữ liệu sai → 400 VALIDATION_FAILED, nêu từng ô', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer();
  const res = await call('PUT', '/me/push-tokens', {
    body: { token: 'có dấu cách', platform: 'windows', extra: 1 },
    headers: auth(lan),
  });
  assert.equal(res.status, 400);
  assert.equal(res.body.error.code, 'VALIDATION_FAILED');
  assert.deepEqual(Object.keys(res.body.error.details.fields).sort(), ['extra', 'platform', 'token']);
  assert.deepEqual(await tokensOf(lan), []);
});

test('việc 25, 26 chỉ cho khách: nhân viên → 403 FORBIDDEN', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const staff = await newCustomer(0, 'staff');
  const put = await call('PUT', '/me/push-tokens', { body: { token: fcmToken('nv'), platform: 'android' }, headers: auth(staff) });
  assert.equal(put.status, 403);
  assert.equal(put.body.error.code, 'FORBIDDEN');
  assert.equal((await call('DELETE', '/me/push-tokens/abc', { headers: auth(staff) })).status, 403);
});

test('việc 26 (Đăng xuất): xóa mã của mình; mã của người khác không bị đụng, vẫn trả removed: true', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer();
  const bao = await newCustomer();
  const lanToken = fcmToken('lan');
  const baoToken = fcmToken('bao');
  await call('PUT', '/me/push-tokens', { body: { token: lanToken, platform: 'android' }, headers: auth(lan) });
  await call('PUT', '/me/push-tokens', { body: { token: baoToken, platform: 'ios' }, headers: auth(bao) });

  const other = await call('DELETE', `/me/push-tokens/${encodeURIComponent(baoToken)}`, { headers: auth(lan) });
  assert.deepEqual(other.body, { data: { removed: true } });
  assert.equal((await tokensOf(bao)).length, 1, 'Lan không xóa được mã của Bảo');

  for (let i = 0; i < 2; i++) {
    const res = await call('DELETE', `/me/push-tokens/${encodeURIComponent(lanToken)}`, { headers: auth(lan) });
    assert.equal(res.status, 200);
    assert.deepEqual(res.body, { data: { removed: true } });
  }
  assert.deepEqual(await tokensOf(lan), []);
});

test('cùng điện thoại, Lan đăng xuất rồi Bảo đăng nhập: mã chuyển sang Bảo, Lan không còn nhận', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer();
  const bao = await newCustomer();
  const token = fcmToken('chung');
  await call('PUT', '/me/push-tokens', { body: { token, platform: 'android' }, headers: auth(lan) });
  await call('PUT', '/me/push-tokens', { body: { token, platform: 'android' }, headers: auth(bao) });
  assert.deepEqual(await tokensOf(lan), []);
  assert.deepEqual(await tokensOf(bao), [{ token, platform: 'android' }]);
});

test('đơn sẵn sàng: gửi tới mọi điện thoại của chủ đơn (Lan), Bảo không nhận', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const fake = fakeTransport();
  pushService.setTransport(fake.send);
  const lan = await newCustomer();
  const bao = await newCustomer();
  const staff = await newCustomer(0, 'staff');
  const lanPhone = fcmToken('lan-dt');
  const lanTablet = fcmToken('lan-mtb');
  const baoPhone = fcmToken('bao-dt');
  await call('PUT', '/me/push-tokens', { body: { token: lanPhone, platform: 'android' }, headers: auth(lan) });
  await call('PUT', '/me/push-tokens', { body: { token: lanTablet, platform: 'ios' }, headers: auth(lan) });
  await call('PUT', '/me/push-tokens', { body: { token: baoPhone, platform: 'android' }, headers: auth(bao) });
  const code = await placeOrder(call, lan);
  await placeOrder(call, bao);

  await call('POST', `/orders/${code}/status`, { body: { status: 'preparing' }, headers: auth(staff) });
  await pushService.idle();
  assert.equal(fake.sent.length, 0, 'đang pha thì chưa gửi');

  const ready = await call('POST', `/orders/${code}/status`, { body: { status: 'ready' }, headers: auth(staff) });
  assert.equal(ready.status, 200);
  await pushService.idle();
  assert.equal(fake.sent.length, 1);
  assert.deepEqual(fake.sent[0].tokens.sort(), [lanPhone, lanTablet].sort());
  assert.ok(!fake.sent[0].tokens.includes(baoPhone), 'Bảo không nhận thông báo đơn của Lan');
  assert.equal(fake.sent[0].body, `Đơn ${code} của bạn đã sẵn sàng`);
  assert.deepEqual(fake.sent[0].data, { type: 'order_ready', order_code: code });

  // Bấm "Xong" lần nữa: trạng thái không đổi → không gửi lại.
  await call('POST', `/orders/${code}/status`, { body: { status: 'ready' }, headers: auth(staff) });
  await pushService.idle();
  assert.equal(fake.sent.length, 1);
});

test('mã không còn dùng được → xóa khỏi danh sách; mã lỗi tạm thời và mã tốt vẫn giữ', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer();
  const staff = await newCustomer(0, 'staff');
  const good = fcmToken('tot');
  const gone = fcmToken('da-go-app');
  const broken = fcmToken('sai-dang');
  const busy = fcmToken('firebase-ban');
  for (const token of [good, gone, broken, busy]) {
    await call('PUT', '/me/push-tokens', { body: { token, platform: 'android' }, headers: auth(lan) });
  }
  const fake = fakeTransport({
    [gone]: 'messaging/registration-token-not-registered',
    [broken]: 'messaging/invalid-registration-token',
    [busy]: 'messaging/server-unavailable',
  });
  pushService.setTransport(fake.send);

  const code = await placeOrder(call, lan);
  await call('POST', `/orders/${code}/status`, { body: { status: 'preparing' }, headers: auth(staff) });
  await call('POST', `/orders/${code}/status`, { body: { status: 'ready' }, headers: auth(staff) });
  await pushService.idle();

  assert.equal(fake.sent.length, 1);
  assert.deepEqual((await tokensOf(lan)).map((r) => r.token).sort(), [good, busy].sort());
});

test('Firebase lỗi hẳn: việc 22 vẫn trả 200, đơn vẫn sẵn sàng, mã vẫn giữ', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer();
  const staff = await newCustomer(0, 'staff');
  const token = fcmToken('lan');
  await call('PUT', '/me/push-tokens', { body: { token, platform: 'android' }, headers: auth(lan) });
  pushService.setTransport(async () => {
    throw Object.assign(new Error('Firebase không trả lời'), { code: 'app/network-error' });
  });
  const errors = t.mock.method(console, 'error', () => {});

  const code = await placeOrder(call, lan);
  await call('POST', `/orders/${code}/status`, { body: { status: 'preparing' }, headers: auth(staff) });
  const ready = await call('POST', `/orders/${code}/status`, { body: { status: 'ready' }, headers: auth(staff) });
  await pushService.idle();

  assert.equal(ready.status, 200);
  assert.equal(ready.body.data.status, 'ready');
  assert.equal((await tokensOf(lan)).length, 1);
  const logged = errors.mock.calls.map((c) => c.arguments.join(' ')).join('\n');
  assert.match(logged, /app\/network-error/);
  assert.ok(!logged.includes(token), 'không ghi mã điện thoại ra log');
});

test('xóa tài khoản (việc 6): xóa luôn mọi mã điện thoại của khách', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer();
  await call('PUT', '/me/push-tokens', { body: { token: fcmToken('lan'), platform: 'android' }, headers: auth(lan) });
  const res = await call('DELETE', '/me', { headers: auth(lan) });
  assert.equal(res.status, 200, JSON.stringify(res.body));
  assert.deepEqual(await tokensOf(lan), []);
});
