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
