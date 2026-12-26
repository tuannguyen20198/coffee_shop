// Đăng ký quán mới rồi bán được ngay, chỉ bằng API.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const db = require('../src/repositories/db');
const { slugify } = require('../src/services/signupService');
const { startServer, dbSkip, closeDb, auth, newCustomer } = require('./helpers');

after(closeDb);

test('slugify bỏ dấu tiếng Việt', () => {
  assert.equal(slugify('  Cơm Tấm Đệ Nhất — Quận 3! '), 'com-tam-de-nhat-quan-3');
  assert.equal(slugify('***'), '');
});

test('đăng ký quán: có menu mẫu, bán được ngay, đường dẫn riêng', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const tag = randomUUID().slice(0, 8);
  const form = { shop_name: `Cơm Thử ${tag}`, owner_name: 'Cô Ba', phone: '0901112222', address: '1 Lê Lợi' };
  const register = (headers, extra) => call('POST', '/shops', { body: { ...form, ...extra }, headers });

  assert.equal((await register({})).status, 401);
  const owner = auth(await newCustomer());
  assert.equal((await register(owner, { phone: 'abc' })).status, 400);
  assert.equal((await register(owner, { slug: 'Có Dấu' })).status, 400);
  assert.equal((await register(owner, { slug: 'admin' })).status, 409);
  assert.equal((await register(owner, { plan: 'business' })).status, 400);

  const made = await register(owner);
  assert.equal(made.status, 201);
  const slug = `com-thu-${tag}`;
  assert.equal(made.body.data.slug, slug);
  assert.equal(made.body.data.plan, 'free');
  assert.equal((await register(owner)).body.error.code, 'ALREADY_IN_SHOP');

  // Không nêu quán: chủ mới vẫn vào đúng quán mình và bán được.
  const menu = (await call('GET', '/pos/menu', { headers: owner })).body.data;
  const products = menu.categories.flatMap((c) => c.products ?? []).concat(menu.products ?? []);
  const rice = products.find((p) => p.name === 'Cơm sườn');
  assert.ok(rice, JSON.stringify(menu).slice(0, 300));
  const sale = await call('POST', '/pos/orders', {
    body: { request_id: randomUUID(), items: [{ product_id: rice.id, quantity: 2 }], cash_received: 100000 }, headers: owner,
  });
  assert.equal(sale.status, 201);
  assert.equal(sale.body.data.total, 70000);
  assert.equal((await call('GET', '/pos/tables', { headers: owner })).body.data.length, 5);

  // Trùng tên quán thì đường dẫn thêm số; đường dẫn tự chọn đã có người dùng thì báo.
  const second = auth(await newCustomer());
  assert.equal((await register(second, { slug })).body.error.code, 'SLUG_TAKEN');
  assert.equal((await register(second)).body.data.slug, `${slug}-2`);

  // Hồ sơ: đổi tên, logo, màu; trang công khai thấy, không lộ tên chủ quán.
  const save = (body) => call('PUT', '/pos/admin/shop', { body, headers: owner });
  assert.equal((await save({ name: 'Mới', color: 'đỏ' })).status, 400);
  assert.equal((await save({ name: 'Mới', logo_url: 'http://x' })).status, 400);
  assert.equal((await save({ name: `Mới ${tag}`, color: '#aa3300', logo_url: 'https://x.test/l.png' })).status, 200);
  const info = (await call('GET', '/shop/info', { headers: { 'x-shop': slug } })).body.data;
  assert.deepEqual(info, { name: `Mới ${tag}`, slug, address: null, phone: null, logo_url: 'https://x.test/l.png', color: '#aa3300' });

  // Database cũng chặn: đang ở quán mới thì không sửa được hồ sơ quán khác, không đổi được gói.
  const shopId = (await db.query('SELECT id FROM shops WHERE slug = $1', [slug])).rows[0].id;
  const inShop = (sql) => db.runInShop({ shopId, chosen: true }, () => db.query(sql));
  assert.equal((await inShop("UPDATE shops SET name = 'bị sửa' WHERE id = 1")).rowCount, 0);
  await assert.rejects(inShop("UPDATE shops SET plan = 'business'"), { code: '42501' });
});
