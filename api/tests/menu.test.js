// Việc 7 — thực đơn.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { buildMenu } = require('../src/services/menuService');
const { startServer, dbSkip, closeDb } = require('./helpers');

after(closeDb);

test('buildMenu gom món theo nhóm và tùy chọn theo size/ice/sugar', () => {
  const menu = buildMenu(
    [
      { id: 1, category_id: 10, category_name: 'Cà phê', name: 'Bạc xỉu', description: null, image_url: null, base_price: 32000 },
      { id: 2, category_id: 20, category_name: 'Bánh', name: 'Bánh mì', description: 'Giòn', image_url: null, base_price: 15000 },
    ],
    [
      { id: 5, product_id: 1, option_group: 'size', name: 'M', price_delta: 0, is_default: true },
      { id: 6, product_id: 1, option_group: 'size', name: 'L', price_delta: 6000, is_default: false },
      { id: 7, product_id: 1, option_group: 'ice', name: 'Ít đá', price_delta: 0, is_default: false },
    ],
  );
  assert.equal(menu.categories.length, 2);
  const bacXiu = menu.categories[0].products[0];
  assert.equal(bacXiu.price, 32000);
  assert.deepEqual(bacXiu.options.size.map((o) => o.name), ['M', 'L']);
  assert.equal(bacXiu.options.ice.length, 1);
  assert.deepEqual(bacXiu.options.sugar, []);
  assert.deepEqual(menu.categories[1].products[0].options, { size: [], ice: [], sugar: [] });
});

test('GET /menu trả thực đơn, không có món tạm ẩn', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const res = await call('GET', '/menu');
  assert.equal(res.status, 200);
  const products = res.body.data.categories.flatMap((c) => c.products);
  assert.ok(products.length > 0);
  assert.ok(!products.some((p) => p.name === 'Trà vải'), 'Trà vải đang ẩn trong dữ liệu mẫu');
  for (const p of products) {
    assert.equal(typeof p.price, 'number');
    assert.ok(Number.isInteger(p.price));
    assert.deepEqual(Object.keys(p.options), ['size', 'ice', 'sugar']);
  }
});

test('địa chỉ không có trả 404 đúng khuôn lỗi', async (t) => {
  const call = await startServer(t);
  const res = await call('GET', '/khong-co');
  assert.equal(res.status, 404);
  assert.deepEqual(res.body, { error: { code: 'NOT_FOUND', message: 'Không tìm thấy.' } });
});

// ---------- Việc 23 — xem một món ----------
const db = require('../src/repositories/db');
const { buildProductDetail } = require('../src/services/menuService');

test('buildProductDetail: thêm nhóm và is_available, tùy chọn như việc 7', () => {
  const product = { id: 1, category_id: 10, category_name: 'Cà phê', name: 'Bạc xỉu', description: null, image_url: null, base_price: 32000, is_hidden: true };
  const detail = buildProductDetail(product, [
    { id: 5, product_id: 1, option_group: 'size', name: 'M', price_delta: 0, is_default: true },
    { id: 6, product_id: 1, option_group: 'size', name: 'L', price_delta: 10000, is_default: false },
  ]);
  assert.deepEqual(detail, {
    id: 1,
    category: { id: 10, name: 'Cà phê' },
    name: 'Bạc xỉu',
    description: null,
    image_url: null,
    price: 32000,
    options: {
      size: [{ id: 5, name: 'M', price_delta: 0, is_default: true }, { id: 6, name: 'L', price_delta: 10000, is_default: false }],
      ice: [],
      sugar: [],
    },
    is_available: false,
  });
});

test('GET /menu/products/{id}: món đang bán, món tạm hết, món không có, mã sai dạng', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const idOf = async (name) => Number((await db.query('SELECT id FROM products WHERE name = $1', [name])).rows[0].id);

  // Món đang bán: như trong thực đơn (việc 7), thêm nhóm và is_available: true. Không cần đăng nhập.
  const muoi = await idOf('Cà phê muối');
  let res = await call('GET', `/menu/products/${muoi}`);
  assert.equal(res.status, 200);
  const menu = await call('GET', '/menu');
  const inMenu = menu.body.data.categories.flatMap((c) => c.products).find((p) => p.id === muoi);
  const { category, is_available: available, ...rest } = res.body.data;
  assert.deepEqual(rest, inMenu, 'cùng dữ liệu với việc 7');
  assert.equal(available, true);
  assert.equal(category.name, 'Cà phê');
  assert.deepEqual(res.body.data.options.size.map((o) => [o.name, o.price_delta]), [['M', 0], ['L', 10000]]);

  // Món tạm ẩn (Trà vải trong dữ liệu mẫu): không có ở việc 7 nhưng việc 23 vẫn trả, is_available: false.
  const vai = await idOf('Trà vải');
  assert.ok(!menu.body.data.categories.flatMap((c) => c.products).some((p) => p.id === vai));
  res = await call('GET', `/menu/products/${vai}`);
  assert.equal(res.status, 200);
  assert.equal(res.body.data.name, 'Trà vải');
  assert.equal(res.body.data.is_available, false);

  // Không có hoặc sai dạng: 404 PRODUCT_NOT_FOUND.
  for (const id of ['999999999', 'abc', '0', '-1', '1.5', '01', '1e3', '9999999999999999999']) {
    res = await call('GET', `/menu/products/${encodeURIComponent(id)}`);
    assert.equal(res.status, 404, id);
    assert.deepEqual(res.body.error, { code: 'PRODUCT_NOT_FOUND', message: 'Không tìm thấy món này.' }, id);
  }
});
