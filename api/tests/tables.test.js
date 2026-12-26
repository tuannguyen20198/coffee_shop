// Ăn tại quán: mở bàn, gọi thêm không cộng đôi, bưng / bỏ món, chuyển bàn, thu tiền, quản lý bàn.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);

test('một lượt khách ngồi bàn', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers = staff) => call('POST', path, { body, headers });
  const category = (await post('/pos/admin/categories', { name: `Bàn ${tag}` }, owner)).body.data;
  const product = (await post('/pos/admin/products', { category_id: Number(category.id), name: `Cơm bàn ${tag}`, price: 30000 }, owner)).body.data;
  const items = (quantity) => [{ product_id: Number(product.id), quantity }];
  const addTable = async (n) => (await post('/pos/admin/tables', { name: `${n}-${tag}` }, owner)).body.data;
  const a = await addTable('A');
  const b = await addTable('B');
  assert.equal((await post('/pos/admin/tables', { name: `A-${tag}` }, owner)).status, 400);
  assert.equal((await post('/pos/admin/tables', { name: 'x' })).status, 403);

  const batch = { request_id: randomUUID(), items: items(2) };
  const opened = await post(`/pos/tables/${a.id}/items`, batch);
  assert.equal(opened.status, 201, JSON.stringify(opened.body));
  assert.equal(opened.body.data.order.total, 60000);
  assert.equal((await post(`/pos/tables/${a.id}/items`, batch)).body.data.order.total, 60000);
  const more = (await post(`/pos/tables/${a.id}/items`, { request_id: randomUUID(), items: items(1) })).body.data.order;
  assert.equal(more.total, 90000);
  assert.equal(more.order_code, opened.body.data.order.order_code);

  const [first, second] = more.items;
  const served = await call('PATCH', `/pos/tables/${a.id}/items/${first.id}`, { body: { served: true }, headers: staff });
  assert.equal(served.body.data.order.items[0].served, true, JSON.stringify(served.body));
  assert.equal((await call('DELETE', `/pos/tables/${a.id}/items/${first.id}`, { headers: staff })).status, 403);
  const removed = await call('DELETE', `/pos/tables/${a.id}/items/${second.id}`, { headers: staff });
  assert.equal(removed.body.data.order.total, 60000);

  assert.equal((await post(`/pos/tables/${a.id}/move`, { to_table_id: Number(b.id) })).body.data.order.total, 60000);
  assert.equal((await post(`/pos/tables/${a.id}/pay`, { payment_method: 'vietqr', expected_total: 60000 })).body.error.code, 'TABLE_EMPTY');
  const hide = () => call('PATCH', `/pos/admin/tables/${b.id}`, { body: { is_hidden: true }, headers: owner });
  assert.equal((await hide()).body.error.code, 'TABLE_BUSY');

  const report = async () => (await call('GET', '/pos/reports/day', { headers: owner })).body.data;
  const before = await report();
  const pay = (expected_total, cash_received) => post(`/pos/tables/${b.id}/pay`, { payment_method: 'cash', expected_total, cash_received });
  assert.equal((await pay(30000, 100000)).body.error.code, 'TOTAL_CHANGED');
  assert.equal((await pay(60000, 50000)).body.error.code, 'CASH_NOT_ENOUGH');
  const paid = await pay(60000, 100000);
  assert.equal(paid.body.data.change, 40000, JSON.stringify(paid.body));
  assert.equal((await report()).revenue - before.revenue, 60000);
  assert.equal((await hide()).status, 200);

  // Bỏ hết món thì bàn trống lại.
  const again = (await post(`/pos/tables/${a.id}/items`, { request_id: randomUUID(), items: items(1) })).body.data.order;
  const empty = await call('DELETE', `/pos/tables/${a.id}/items/${again.items[0].id}`, { headers: staff });
  assert.equal(empty.body.data.order, null, JSON.stringify(empty.body));
});
