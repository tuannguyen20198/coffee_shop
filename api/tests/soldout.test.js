// Báo hết món trong ngày và sắp xếp thực đơn.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const db = require('../src/repositories/db');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);

test('báo hết món: không bán, không hiện cho khách, hôm sau tự bán lại', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers = owner) => call('POST', path, { body, headers });
  const category = (await post('/pos/admin/categories', { name: `Hết ${tag}` })).body.data;
  const add = async (name) => (await post('/pos/admin/products', { category_id: Number(category.id), name: `${name} ${tag}`, price: 30000 })).body.data;
  const first = await add('Món một');
  const second = await add('Món hai');
  const menu = async (path = '/pos/menu', headers = staff) => (await call('GET', path, { headers })).body.data.products;
  const mine = async () => (await menu()).filter((p) => Number(p.category_id) === Number(category.id)).map((p) => Number(p.id));
  assert.deepEqual(await mine(), [Number(first.id), Number(second.id)]);

  // Đổi thứ tự: chỉ chủ quán.
  const order = { ids: [Number(second.id), Number(first.id)] };
  assert.equal((await call('PUT', '/pos/admin/products/order', { body: order, headers: staff })).status, 403);
  assert.equal((await call('PUT', '/pos/admin/products/order', { body: { ids: [1, 1] }, headers: owner })).status, 400);
  assert.equal((await call('PUT', '/pos/admin/products/order', { body: order, headers: owner })).status, 200);
  assert.deepEqual(await mine(), order.ids);

  // Nhân viên báo hết được.
  const soldOut = (sold_out) => post(`/pos/products/${first.id}/sold-out`, { sold_out }, staff);
  assert.equal((await soldOut(true)).status, 200);
  const find = async () => (await menu()).find((p) => Number(p.id) === Number(first.id));
  assert.equal((await find()).sold_out, true);
  assert.equal((await menu('/shop/menu', {})).some((p) => Number(p.id) === Number(first.id)), false);
  const sell = () => post('/pos/orders', {
    request_id: randomUUID(), items: [{ product_id: Number(first.id), quantity: 1 }], cash_received: 30000,
  }, staff);
  assert.equal((await sell()).body.error.code, 'PRODUCT_UNAVAILABLE');

  // Ngày báo hết đã qua thì bán lại.
  await db.query('UPDATE products SET sold_out_on = sold_out_on - 1 WHERE id = $1', [first.id]);
  assert.equal((await find()).sold_out, false);
  assert.equal((await sell()).status, 201);
  assert.equal((await soldOut('x')).status, 400);
});

test('số suất mỗi ngày: hết thì không nhận thêm, hủy đơn thì trả suất', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers = staff) => call('POST', path, { body, headers });
  const category = (await post('/pos/admin/categories', { name: `Suất ${tag}` }, owner)).body.data;
  const product = (await post('/pos/admin/products',
    { category_id: Number(category.id), name: `Sườn cọng ${tag}`, price: 50000, daily_limit: 3 }, owner)).body.data;
  const item = (quantity) => ({ product_id: Number(product.id), quantity });
  const sell = (...items) => post('/pos/orders', {
    request_id: randomUUID(), items, cash_received: 1_000_000,
  });
  const find = async (path = '/pos/menu', headers = staff) => (await call('GET', path, { headers })).body.data
    .products.find((p) => Number(p.id) === Number(product.id));
  assert.equal((await find()).remaining, 3);

  const first = await sell(item(2));
  assert.equal(first.status, 201, JSON.stringify(first.body));
  assert.equal((await find()).remaining, 1);
  // Hai dòng cùng một món cộng lại mới tính.
  const over = await sell(item(1), item(1));
  assert.equal(over.body.error.code, 'PRODUCT_UNAVAILABLE', JSON.stringify(over.body));
  assert.match(over.body.error.message, /chỉ còn 1 suất/);

  // Đơn của bàn cũng trừ suất.
  const table = (await post('/pos/admin/tables', { name: `S-${tag}` }, owner)).body.data;
  const add = () => post(`/pos/tables/${table.id}/items`, { request_id: randomUUID(), items: [item(1)] });
  const seated = (await add()).body.data;
  assert.equal((await find()).remaining, 0);
  assert.equal((await add()).body.error.code, 'PRODUCT_UNAVAILABLE');
  assert.equal(await find('/shop/menu', {}), undefined);

  // Bỏ món khỏi bàn, hủy đơn: trả lại suất.
  await call('DELETE', `/pos/tables/${table.id}/items/${seated.order.items[0].id}`, { headers: staff });
  await post(`/pos/orders/${first.body.data.order_code}/cancel`, { reason: 'khách đổi ý' }, owner);
  assert.equal((await find()).remaining, 3);

  // Bỏ giới hạn.
  const patch = (body) => call('PATCH', `/pos/admin/products/${product.id}`, { body, headers: owner });
  assert.equal((await patch({ price: 52000 })).body.data.daily_limit, 3);
  assert.equal((await patch({ daily_limit: null })).body.data.daily_limit, null);
  assert.equal((await find()).remaining, null);
  assert.equal((await patch({ daily_limit: -1 })).status, 400);
});
