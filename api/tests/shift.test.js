// Chốt ca và màn hình bếp. Một file để các bài dùng chung database không chạy chen nhau.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);

async function setup(t) {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers = staff) => call('POST', path, { body, headers });
  const category = (await post('/pos/admin/categories', { name: `Ca ${tag}` }, owner)).body.data;
  const product = (await post('/pos/admin/products', { category_id: Number(category.id), name: `Cơm ca ${tag}`, price: 30000 }, owner)).body.data;
  const items = [{ product_id: Number(product.id), quantity: 1 }];
  const sell = async () => (await post('/pos/orders', { request_id: randomUUID(), items, cash_received: 30000 })).body.data;
  return { call, owner, staff, tag, post, items, sell };
}

test('mở ca, bán, chốt ca: lệch tiền hiện rõ; nhân viên không thấy số phải có', { skip: dbSkip }, async (t) => {
  const { call, owner, staff, post, sell } = await setup(t);
  const get = async (headers) => (await call('GET', '/pos/shift', { headers })).body.data;
  if (await get(owner)) await post('/pos/shift/close', { counted_cash: 0 }, owner);
  const earlier = await sell();
  await new Promise((r) => setTimeout(r, 20));
  assert.equal((await post('/pos/shift/open', { opening_cash: 500000 })).status, 201);
  assert.equal((await post('/pos/shift/open', { opening_cash: 1 })).body.error.code, 'SHIFT_ALREADY_OPEN');

  const sold = await sell();
  await post(`/pos/orders/${earlier.order_code}/cancel`, { reason: 'trả lại' }, owner);
  const cancelled = await sell();
  await post(`/pos/orders/${cancelled.order_code}/cancel`, { reason: 'bấm nhầm' }, owner);
  assert.ok(sold.order_code);
  assert.equal((await get(staff)).expected_cash, null);
  assert.equal((await get(owner)).expected_cash, 500000);

  assert.equal((await post('/pos/shift/close', { counted_cash: 1, paid_out: 5000 })).status, 400);
  const closed = (await post('/pos/shift/close', { counted_cash: 470000, paid_out: 20000, note: 'mua đá' })).body.data;
  assert.equal(closed.cash_sales, 30000, JSON.stringify(closed));
  assert.equal(closed.refunds, 30000);
  assert.equal(closed.expected_cash, 480000);
  assert.equal(closed.counted_cash, 470000);
  assert.equal(closed.difference, -10000);
  assert.equal(await get(owner), null);
  assert.equal((await post('/pos/shift/close', { counted_cash: 0 })).body.error.code, 'NO_OPEN_SHIFT');
  assert.equal((await call('GET', '/pos/admin/shifts', { headers: staff })).status, 403);
});

test('bếp thấy đơn mang về và món của bàn; bấm Xong thì hết', { skip: dbSkip }, async (t) => {
  const { call, owner, staff, tag, post, items, sell } = await setup(t);
  const kitchen = async () => (await call('GET', '/pos/kitchen', { headers: staff })).body.data;
  const takeaway = await sell();
  const table = (await post('/pos/admin/tables', { name: `B-${tag}` }, owner)).body.data;
  const order = (await post(`/pos/tables/${table.id}/items`, { request_id: randomUUID(), items })).body.data.order;

  const tickets = await kitchen();
  const atTable = tickets.find((x) => x.order_code === order.order_code);
  assert.equal(atTable.table_name, `B-${tag}`, JSON.stringify(tickets));
  assert.ok(tickets.some((x) => x.order_code === takeaway.order_code));

  // Gọi thêm sau khi bếp đã thấy phiếu: bấm Xong không nuốt mất món mới.
  await post(`/pos/tables/${table.id}/items`, { request_id: randomUUID(), items });
  await post(`/pos/kitchen/${order.order_code}/done`, { item_ids: atTable.items.map((i) => i.id) });
  await post(`/pos/kitchen/${takeaway.order_code}/done`, { item_ids: [] });
  const left = await kitchen();
  assert.equal(left.find((x) => x.order_code === order.order_code).items.length, 1);
  assert.ok(!left.some((x) => x.order_code === takeaway.order_code));
});
