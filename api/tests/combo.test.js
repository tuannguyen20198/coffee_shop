// Combo và tích điểm.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const db = require('../src/repositories/db');
const { portionPrice } = require('../src/services/loyaltyService');
const { applyCombos } = require('../src/services/comboService');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);

test('giá một phần được tặng là phần cơm rẻ nhất', () => {
  assert.equal(portionPrice([{ unit_price: 45000, points: 1 }, { unit_price: 70000, points: 2 }, { unit_price: 5000, points: 0 }]), 35000);
  assert.equal(portionPrice([{ unit_price: 5000, points: 0 }]), 0);
});

test('combo hết theo món bên trong', () => {
  const [combo] = applyCombos(
    [{ id: 1, sold_out: false, remaining: null }, { id: 2, sold_out: false, remaining: 5 }],
    [{ combo_id: 1, product_id: 2, quantity: 2, name: 'Cơm' }],
  );
  assert.equal(combo.remaining, 2);
});

// Tạo nhóm, một phần cơm, một món nước và combo "cơm + nước".
async function shop(t) {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers = staff) => call('POST', path, { body, headers });
  const category = (await post('/pos/admin/categories', { name: `Combo ${tag}` }, owner)).body.data;
  const add = async (name, price, extra = {}) => {
    const res = await post('/pos/admin/products',
      { category_id: Number(category.id), name: `${name} ${tag}`, price, ...extra }, owner);
    assert.equal(res.status, 201, JSON.stringify(res.body));
    return Number(res.body.data.id);
  };
  const rice = await add('Cơm', 40000, { earns_point: true, daily_limit: 20 });
  const drink = await add('Trà', 10000);
  const combo = await add('Phần đầy đủ', 45000,
    { combo_items: [{ product_id: rice, quantity: 1 }, { product_id: drink, quantity: 1 }] });
  return { call, owner, staff, post, add, rice, drink, combo };
}

test('combo: một giá, trừ số suất món bên trong, không lồng nhau', { skip: dbSkip }, async (t) => {
  const { call, owner, staff, post, add, rice, drink, combo } = await shop(t);
  const find = async (id, path = '/pos/menu') => (await call('GET', path, { headers: staff })).body.data.products
    .find((p) => Number(p.id) === id);
  assert.equal((await find(combo)).remaining, 20);
  assert.equal((await find(combo, '/shop/menu')).combo_items.length, 2);

  const sold = await post('/pos/orders', { request_id: randomUUID(), items: [{ product_id: combo, quantity: 3 }], cash_received: 135000 });
  assert.equal(sold.status, 201, JSON.stringify(sold.body));
  assert.equal(sold.body.data.total, 135000);
  assert.deepEqual(sold.body.data.items[0].parts.map((p) => p.product_id), [rice, drink]);
  assert.equal((await find(rice)).remaining, 17);
  assert.equal((await find(combo)).remaining, 17);

  // Cơm lẻ và cơm trong combo cộng chung khi kiểm số suất.
  const over = await post('/pos/orders', {
    request_id: randomUUID(), items: [{ product_id: combo, quantity: 9 }, { product_id: rice, quantity: 9 }], cash_received: 900000,
  });
  assert.equal(over.body.error.code, 'PRODUCT_UNAVAILABLE');

  // Báo hết món bên trong thì combo cũng ngừng bán.
  await post(`/pos/products/${drink}/sold-out`, { sold_out: true });
  assert.equal((await find(combo)).sold_out, true);
  assert.equal((await find(combo, '/shop/menu')), undefined);

  const nested = await post('/pos/admin/products',
    { category_id: 1, name: `Lồng ${randomUUID()}`, price: 1, combo_items: [{ product_id: combo, quantity: 1 }] }, owner);
  assert.equal(nested.status, 400);
  const other = await add('Món khác', 1000);
  const inside = await call('PATCH', `/pos/admin/products/${rice}`,
    { body: { combo_items: [{ product_id: other, quantity: 1 }] }, headers: owner });
  assert.equal(inside.status, 400);
});

test('tích điểm: đủ 10 phần được tặng một, hủy đơn thì trả điểm', { skip: dbSkip }, async (t) => {
  const { call, owner, post, rice, combo } = await shop(t);
  const phone = `09${String(Date.now()).slice(-8)}`;
  const loyalty = async (on) => db.query(
    `INSERT INTO pos_settings (id, open_time, close_time, online_mode, loyalty_enabled) VALUES (1, '05:00', '14:00', 'auto', $1)
     ON CONFLICT (id) DO UPDATE SET loyalty_enabled = $1`, [on]);
  await loyalty(true);
  t.after(() => loyalty(false));
  const points = async () => (await post('/pos/loyalty', { phone })).body.data.points;
  const sell = (items, extra) => post('/pos/orders', { request_id: randomUUID(), items, cash_received: 1_000_000, phone, ...extra });
  const one = [{ product_id: rice, quantity: 1 }];

  assert.equal((await sell(one, { redeem: true })).body.error.code, 'REWARD_UNAVAILABLE');
  assert.equal((await sell([{ product_id: rice, quantity: 6 }])).status, 201);
  assert.equal((await sell([{ product_id: combo, quantity: 4 }])).status, 201);
  assert.equal(await points(), 10);

  const quote = await post('/pos/quote', { items: one, phone, redeem: true });
  assert.equal(quote.body.data.total, 0);
  const free = await sell([{ product_id: rice, quantity: 2 }], { redeem: true });
  assert.equal(free.status, 201, JSON.stringify(free.body));
  assert.equal(free.body.data.total, 40000);
  assert.equal(free.body.data.discount, 40000);
  assert.equal(await points(), 1); // 1 phần trả tiền; phần được tặng không sinh điểm

  await post(`/pos/orders/${free.body.data.order_code}/cancel`, { reason: 'thử' }, owner);
  assert.equal(await points(), 10);

  // Thu tiền một bàn cũng đổi được.
  const table = (await post('/pos/admin/tables', { name: `T${randomUUID().slice(0, 6)}` }, owner)).body.data;
  await post(`/pos/tables/${table.id}/items`, { request_id: randomUUID(), items: one });
  const paid = await post(`/pos/tables/${table.id}/pay`,
    { payment_method: 'cash', expected_total: 0, cash_received: 0, phone, redeem: true });
  assert.equal(paid.status, 200, JSON.stringify(paid.body));
  assert.equal(await points(), 0);
  await call('PATCH', `/pos/admin/tables/${table.id}`, { body: { is_hidden: true }, headers: owner });
  assert.equal((await call('POST', '/pos/loyalty', { body: { phone }, headers: {} })).status, 401);
});
