// Quản trị nền tảng: chỉ Super Admin; khóa quán, gia hạn, đặt giá gói, khóa tài khoản, hỗ trợ, thông báo.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const db = require('../src/repositories/db');
const router = require('../src/routes/adminRoutes');
const { startServer, dbSkip, closeDb, auth, newCustomer } = require('./helpers');

after(closeDb);

async function world(t) {
  const call = await startServer(t);
  const adminId = await newCustomer();
  await db.query('UPDATE users SET is_super_admin = true WHERE id = $1', [adminId]);
  const admin = auth(adminId);
  const ownerId = await newCustomer();
  const owner = auth(ownerId);
  const made = await call('POST', '/shops', {
    body: { shop_name: `Quán ${randomUUID().slice(0, 8)}`, owner_name: 'A', phone: '0901234567', address: 'x' }, headers: owner,
  });
  const { slug, name } = made.body.data;
  const shopId = (await db.query('SELECT id FROM shops WHERE slug = $1', [slug])).rows[0].id;
  const as = (headers) => async (method, path, body) => call(method, path, { body, headers });
  return { call, admin: as(admin), owner: as(owner), ownerId, ownerHeaders: owner, shopId, slug, name };
}

test('chủ quán không vào được bất kỳ route quản trị nào', { skip: dbSkip }, async (t) => {
  const { owner } = await world(t);
  for (const layer of router.stack.filter((l) => l.route)) {
    const method = Object.keys(layer.route.methods)[0].toUpperCase();
    const path = layer.route.path.replace(':id', '1').replace(':code', 'pro');
    assert.equal((await owner(method, path, method === 'GET' ? undefined : {})).status, 403, `${method} ${path}`);
  }
});

test('khóa quán: quầy và trang đặt món ngừng, vẫn gửi được hỗ trợ; mở lại thì chạy', { skip: dbSkip }, async (t) => {
  const { call, admin, owner, shopId, slug } = await world(t);
  const menu = () => call('GET', '/shop/menu', { headers: { 'x-shop': slug } });
  assert.equal((await admin('PATCH', `/admin/shops/${shopId}`, { status: 'locked' })).body.data.status, 'locked');
  assert.equal((await owner('GET', '/pos/menu')).body.error.code, 'SHOP_LOCKED');
  assert.equal((await menu()).body.error.code, 'SHOP_LOCKED');
  assert.equal((await owner('POST', '/support', { message: 'Sao bị khóa?' })).status, 201);
  const ticket = (await admin('GET', '/admin/support')).body.data.find((r) => r.message === 'Sao bị khóa?' && r.status === 'open');
  await admin('PATCH', `/admin/support/${ticket.id}`, { reply: 'Chưa đóng phí', status: 'closed' });
  assert.equal((await owner('GET', '/support')).body.data[0].reply, 'Chưa đóng phí');
  await admin('PATCH', `/admin/shops/${shopId}`, { status: 'active' });
  assert.equal((await owner('GET', '/pos/menu')).status, 200);
  assert.equal((await menu()).status, 200);
});

test('gia hạn cộng dồn cùng gói, tính doanh thu phần mềm; giá gói sửa được', { skip: dbSkip }, async (t) => {
  const { admin, owner, shopId, name } = await world(t);
  const renew = (body) => admin('POST', `/admin/shops/${shopId}/subscription`, body);
  const before = (await admin('GET', '/admin/overview')).body.data.revenue_total;
  assert.equal((await renew({ plan: 'pro', months: 0, amount: 1 })).status, 400);
  const first = (await renew({ plan: 'pro', months: 1, amount: 100000 })).body.data;
  const second = (await renew({ plan: 'pro', months: 1, amount: 100000 })).body.data;
  assert.equal(first.plan, 'pro');
  assert.ok(second.paid_until > first.paid_until);
  assert.ok((await admin('GET', '/admin/overview')).body.data.revenue_total >= before + 200000);

  const seen = (await owner('GET', '/pos/admin/subscription')).body.data;
  assert.equal(seen.paid_until, second.paid_until);
  assert.equal(seen.payments.length, 2);
  assert.equal(seen.expired, false);
  assert.equal((await renew({ plan: 'free' })).body.data.paid_until, null);

  const price = (await admin('PUT', '/admin/plans/pro', { name: 'PRO', price: 123000 })).body.data.price;
  assert.equal(price, 123000);
  assert.equal((await owner('GET', '/pos/admin/subscription')).body.data.plans.find((p) => p.code === 'pro').price, 123000);
  await admin('PUT', '/admin/plans/pro', { name: 'PRO', price: null });
  assert.ok((await admin('GET', '/admin/log')).body.data.some((l) => l.message.includes(name)));
});

test('khóa tài khoản thì vé đang dùng hết hiệu lực; thông báo tới được quán', { skip: dbSkip }, async (t) => {
  const { admin, owner, ownerId } = await world(t);
  const message = `Bảo trì ${randomUUID()}`;
  const posted = (await admin('POST', '/admin/announcements', { message })).body.data;
  assert.ok((await owner('GET', '/announcements')).body.data.some((a) => a.message === message));
  await admin('PATCH', `/admin/announcements/${posted.id}`, { is_active: false });
  assert.ok(!(await owner('GET', '/announcements')).body.data.some((a) => a.message === message));

  await admin('PATCH', `/admin/users/${ownerId}`, { blocked: true });
  assert.equal((await owner('GET', '/pos/menu')).status, 401);
  await admin('PATCH', `/admin/users/${ownerId}`, { blocked: false });
  assert.equal((await owner('GET', '/pos/menu')).status, 200);
});

test('database chặn quán tự sửa gói, giá, thông báo', { skip: dbSkip }, async (t) => {
  const { shopId } = await world(t);
  for (const sql of ['UPDATE plans SET price = 0', "INSERT INTO announcements (message) VALUES ('x')",
    'DELETE FROM subscription_payments', 'SELECT * FROM platform_log', "UPDATE users SET is_super_admin = true WHERE id = 0",
    'UPDATE users SET blocked_at = NULL WHERE id = 0']) {
    const run = db.runInShop({ shopId, chosen: true }, () => db.query(sql));
    await assert.rejects(run, { code: '42501' }, sql);
  }
});
