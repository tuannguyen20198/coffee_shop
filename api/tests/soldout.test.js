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
