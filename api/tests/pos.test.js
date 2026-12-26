// Bán tại quầy (/pos/*): tính tiền, tiền thừa, không tạo trùng, phân quyền, hủy đơn, báo cáo.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { priceLines, discountAmount } = require('../src/services/posService');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);

const products = [{ id: 1, name: 'Cơm sườn', price: 35000, is_hidden: false }, { id: 2, name: 'Canh', price: 8000, is_hidden: true }];
const toppings = [{ id: 1, name: 'Thêm trứng', price: 7000, is_hidden: false }, { id: 2, name: 'Thêm nước mắm', price: 0, is_hidden: false }];

test('tính tiền: (giá món + topping × số topping) × số phần; topping miễn phí không cộng', () => {
  const [line] = priceLines(
    [{ product_id: 1, quantity: 3, note: 'ít cơm', toppings: [{ id: 1, quantity: 2 }, { id: 2, quantity: 1 }] }],
    products, toppings,
  );
  assert.equal(line.unit_price, 49000);
  assert.equal(line.line_total, 147000);
});

test('món đã ẩn hoặc topping không có thì từ chối', () => {
  assert.throws(() => priceLines([{ product_id: 2, quantity: 1, toppings: [] }], products, toppings), { code: 'PRODUCT_UNAVAILABLE' });
  assert.throws(() => priceLines([{ product_id: 1, quantity: 1, toppings: [{ id: 9, quantity: 1 }] }], products, toppings), { code: 'TOPPING_INVALID' });
});

const rule = {
  is_active: true, today: '2026-12-25', now_time: '11:00', starts_on: '2026-12-01', ends_on: '2026-12-31',
  from_time: null, to_time: null, max_uses: null, used: 0, min_total: 0, product_id: null,
  discount_type: 'percent', discount_value: 10,
};
const lines = [{ product_id: 1, line_total: 70000 }, { product_id: 2, line_total: 8000 }];

test('giảm giá: phần trăm, số tiền, theo món, khung giờ, hết lượt, hóa đơn tối thiểu', () => {
  assert.equal(discountAmount(rule, lines, 78000), 7800);
  assert.equal(discountAmount({ ...rule, discount_type: 'amount', discount_value: 5000 }, lines, 78000), 5000);
  assert.equal(discountAmount({ ...rule, product_id: '2', discount_type: 'amount', discount_value: 20000 }, lines, 78000), 8000);
  for (const [change, reason] of [
    [{ is_active: false }, 'not_found'], [{ today: '2027-01-01' }, 'expired'],
    [{ from_time: '12:00', to_time: '13:00' }, 'time'], [{ max_uses: 1, used: 1 }, 'used_up'],
    [{ min_total: 100000 }, 'min_total'], [{ product_id: '9' }, 'product'],
  ]) {
    assert.throws(() => discountAmount({ ...rule, ...change }, lines, 78000), (e) => e.details.reason === reason, reason);
  }
});

test('mã giảm giá áp vào đơn và hết lượt; cấp rồi thu quyền nhân viên', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers = owner) => call('POST', path, { body, headers });
  const category = (await post('/pos/admin/categories', { name: `Nhóm ${tag}` })).body.data;
  const product = (await post('/pos/admin/products', { category_id: Number(category.id), name: `Món ${tag}`, price: 40000 })).body.data;
  const code = `C${tag}`.toUpperCase();
  const today = new Date(Date.now() + 7 * 3600_000).toISOString().slice(0, 10);
  const made = await post('/pos/admin/discounts', {
    code, discount_type: 'percent', discount_value: 10, starts_on: today, ends_on: today, max_uses: 1,
  });
  assert.equal(made.status, 201, JSON.stringify(made.body));
  const items = [{ product_id: Number(product.id), quantity: 1 }];
  const quoted = await post('/pos/quote', { items, discount_code: code.toLowerCase() });
  assert.equal(quoted.body.data.total, 36000, JSON.stringify(quoted.body));
  const sell = () => post('/pos/orders', { request_id: randomUUID(), items, cash_received: 40000, discount_code: code });
  const first = await sell();
  assert.equal(first.body.data.discount, 4000);
  assert.equal(first.body.data.change, 4000);
  assert.equal((await sell()).body.error.details.reason, 'used_up');

  const email = `nv-${tag}@example.com`;
  const added = await post('/pos/admin/staff', { email });
  assert.equal(added.status, 201, JSON.stringify(added.body));
  const staff = auth(Number(added.body.data.id));
  assert.equal((await call('GET', '/pos/menu', { headers: staff })).status, 200);
  assert.equal((await post('/pos/admin/staff', { email: 'x@example.com' }, staff)).status, 403);
  assert.equal((await call('DELETE', `/pos/admin/staff/${added.body.data.id}`, { headers: owner })).status, 200);
  assert.equal((await call('GET', '/pos/menu', { headers: staff })).status, 403);
});

test('bán món có định mức thì trừ kho, tính giá vốn; hủy đơn trả lại kho', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers = owner) => call('POST', path, { body, headers });
  const get = async (path) => (await call('GET', path, { headers: owner })).body.data;
  const category = (await post('/pos/admin/categories', { name: `Kho ${tag}` })).body.data;
  const product = (await post('/pos/admin/products', { category_id: Number(category.id), name: `Cơm kho ${tag}`, price: 30000 })).body.data;
  const rice = (await post('/pos/admin/ingredients', { name: `Gạo ${tag}`, unit: 'kg', low_stock: 1 })).body.data;
  await post(`/pos/admin/ingredients/${rice.id}/moves`, { kind: 'in', quantity: 10, unit_price: 20000 });
  const recipe = await call('PUT', '/pos/admin/recipes', {
    body: { product_id: Number(product.id), items: [{ ingredient_id: Number(rice.id), quantity: 0.2 }] }, headers: owner,
  });
  assert.equal(recipe.status, 200, JSON.stringify(recipe.body));
  const stockOf = async () => (await get('/pos/admin/ingredients')).find((i) => i.id === rice.id).stock;
  const before = await get('/pos/reports/profit');
  const sold = await post('/pos/orders', { request_id: randomUUID(), items: [{ product_id: Number(product.id), quantity: 3 }], cash_received: 90000 }, staff);
  assert.equal(sold.status, 201, JSON.stringify(sold.body));
  assert.equal(await stockOf(), 9.4);
  await post('/pos/admin/expenses', { category: 'electric', amount: 5000 });
  await post('/pos/admin/expenses', { category: 'ingredient', amount: 7000 });
  const after = await get('/pos/reports/profit');
  assert.equal(after.cogs - before.cogs, 12000);
  assert.equal(after.net_profit - before.net_profit, 90000 - 12000 - 5000);
  assert.equal(after.purchases - before.purchases, 7000);
  assert.equal((await call('GET', '/pos/reports/profit', { headers: staff })).status, 403);

  await post(`/pos/orders/${sold.body.data.order_code}/cancel`, { reason: 'thử' });
  assert.equal(await stockOf(), 10);
  await post(`/pos/admin/ingredients/${rice.id}/moves`, { kind: 'adjust', quantity: 0.5 });
  assert.equal((await get('/pos/admin/ingredients')).find((i) => i.id === rice.id).is_low, true);
  assert.equal((await get(`/pos/admin/ingredients/${rice.id}/moves`)).length, 4);
});

test('bán một đơn từ đầu tới cuối, chỉ chủ quán sửa giá / hủy / xem báo cáo', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const guest = auth(await newCustomer());
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers) => call('POST', path, { body, headers });

  const category = await post('/pos/admin/categories', { name: `Cơm ${tag}` }, owner);
  assert.equal(category.status, 201, JSON.stringify(category.body));
  const product = (await post('/pos/admin/products', { category_id: Number(category.body.data.id), name: `Cơm sườn ${tag}`, price: 35000 }, owner)).body.data;
  const topping = (await post('/pos/admin/toppings', { name: `Trứng ${tag}`, price: 7000 }, owner)).body.data;

  assert.equal((await call('GET', '/pos/menu', { headers: guest })).status, 403);
  assert.equal((await call('PATCH', `/pos/admin/products/${product.id}`, { body: { price: 1 }, headers: staff })).status, 403);
  assert.equal((await call('GET', '/pos/reports/day', { headers: staff })).status, 403);

  const before = (await call('GET', '/pos/reports/day', { headers: owner })).body.data;
  const order = {
    request_id: randomUUID(),
    items: [{ product_id: Number(product.id), quantity: 2, note: 'không hành', toppings: [{ id: Number(topping.id), quantity: 1 }] }],
    cash_received: 100000,
  };
  const short = await post('/pos/orders', { ...order, cash_received: 1000 }, staff);
  assert.equal(short.body.error.code, 'CASH_NOT_ENOUGH');
  assert.equal((await post('/pos/orders', { ...order, payment_method: 'card' }, staff)).status, 400);

  const created = await post('/pos/orders', order, staff);
  assert.equal(created.status, 201, JSON.stringify(created.body));
  assert.equal(created.body.data.total, 84000);
  assert.equal(created.body.data.change, 16000);
  assert.match(created.body.data.order_code, /^TTB-\d{6}-\d{3,}$/);
  const again = await post('/pos/orders', order, staff);
  assert.equal(again.status, 200);
  assert.equal(again.body.data.order_code, created.body.data.order_code);

  const sold = (await call('GET', '/pos/reports/day', { headers: owner })).body.data;
  assert.equal(sold.revenue - before.revenue, 84000);
  assert.equal(sold.orders - before.orders, 1);
  assert.equal(sold.items_sold - before.items_sold, 2);
  assert.equal(sold.dishes.find((d) => d.name === product.name).revenue, 84000);
  assert.equal(sold.toppings.find((d) => d.name === topping.name).quantity, 2);
  assert.equal(sold.last_7_days.length, 7);

  for (const period of ['week', 'month', 'year']) {
    const r = await call('GET', `/pos/reports/day?period=${period}`, { headers: owner });
    assert.equal(r.status, 200, JSON.stringify(r.body));
    assert.ok(r.body.data.revenue >= sold.revenue, period);
  }
  assert.equal((await call('GET', '/pos/reports/day?period=all', { headers: owner })).status, 400);

  const path = `/pos/orders/${created.body.data.order_code}/cancel`;
  assert.equal((await post(path, { reason: 'x' }, staff)).status, 403);
  assert.equal((await post(path, { reason: 'khách đổi ý' }, owner)).body.data.status, 'cancelled');
  const afterCancel = (await call('GET', '/pos/reports/day', { headers: owner })).body.data;
  assert.equal(afterCancel.revenue, before.revenue);
});

test('đổi tên nhóm, chỉ xóa được nhóm trống', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const add = async (name) => (await call('POST', '/pos/admin/categories', { body: { name }, headers: owner })).body.data;
  const empty = await add(`Trống ${tag}`);
  const used = await add(`Có món ${tag}`);
  await call('POST', '/pos/admin/products', { body: { category_id: Number(used.id), name: `Món nhóm ${tag}`, price: 1000 }, headers: owner });

  const renamed = await call('PATCH', `/pos/admin/categories/${empty.id}`, { body: { name: `Mới ${tag}` }, headers: owner });
  assert.equal(renamed.body.data.name, `Mới ${tag}`, JSON.stringify(renamed.body));
  assert.equal((await call('DELETE', `/pos/admin/categories/${empty.id}`, { headers: staff })).status, 403);
  assert.equal((await call('DELETE', `/pos/admin/categories/${used.id}`, { headers: owner })).body.error.code, 'CATEGORY_NOT_EMPTY');
  assert.equal((await call('DELETE', `/pos/admin/categories/${empty.id}`, { headers: owner })).status, 200);
  assert.equal((await call('DELETE', `/pos/admin/categories/${empty.id}`, { headers: owner })).status, 404);
});

test('đơn chuyển khoản: số tiền phải khớp, tính riêng trong doanh thu', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers = owner) => call('POST', path, { body, headers });
  const report = async () => (await call('GET', '/pos/reports/day', { headers: owner })).body.data;
  const category = (await post('/pos/admin/categories', { name: `CK ${tag}` })).body.data;
  const product = (await post('/pos/admin/products', { category_id: Number(category.id), name: `Cơm CK ${tag}`, price: 30000 })).body.data;
  const order = { request_id: randomUUID(), items: [{ product_id: Number(product.id), quantity: 2 }], payment_method: 'vietqr' };

  assert.equal((await post('/pos/orders', order, staff)).status, 400);
  const wrong = await post('/pos/orders', { ...order, transfer_amount: 50000 }, staff);
  assert.equal(wrong.body.error.code, 'TOTAL_CHANGED');
  assert.equal(wrong.body.error.details.total, 60000);

  const before = await report();
  const made = await post('/pos/orders', { ...order, transfer_amount: 60000 }, staff);
  assert.equal(made.status, 201, JSON.stringify(made.body));
  assert.equal(made.body.data.payment_method, 'vietqr');
  assert.equal(made.body.data.cash_received, null);
  assert.equal(made.body.data.change, null);
  const after = await report();
  assert.equal(after.transfer_revenue - before.transfer_revenue, 60000);
  assert.equal(after.cash_revenue, before.cash_revenue);
});
