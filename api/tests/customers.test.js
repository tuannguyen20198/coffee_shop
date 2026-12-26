// Danh sách khách hàng.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);

test('khách hàng: gom theo số điện thoại, chỉ chủ quán xem', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers = owner) => call('POST', path, { body, headers });
  const category = (await post('/pos/admin/categories', { name: `Khách ${tag}` })).body.data;
  const product = (await post('/pos/admin/products',
    { category_id: Number(category.id), name: `Cơm ${tag}`, price: 30000, earns_point: true })).body.data;
  const phone = `08${String(Date.now()).slice(-8)}`;
  const sell = async (quantity, extra) => {
    const res = await post('/pos/orders',
      { request_id: randomUUID(), items: [{ product_id: Number(product.id), quantity }], phone, ...extra }, staff);
    assert.equal(res.status, 201, JSON.stringify(res.body));
    return res.body.data.order_code;
  };
  await sell(2, { cash_received: 60000 });
  await sell(1, { payment_method: 'debt', customer_name: `Anh ${tag}` });
  const dropped = await sell(5, { cash_received: 150000 });
  await post(`/pos/orders/${dropped}/cancel`, { reason: 'thử' });

  const get = (query, headers = owner) => call('GET', `/pos/admin/customers${query}`, { headers });
  const [found, ...others] = (await get(`?q=${phone}`)).body.data;
  assert.equal(others.length, 0);
  const { last_at: lastAt, ...rest } = found;
  assert.match(lastAt, /\+07:00$/);
  assert.deepEqual(rest, { phone, name: `Anh ${tag}`, note: null, orders: 2, spent: 90000, debt: 30000, points: 3 });

  // Tên và ghi chú chủ quán đặt được ưu tiên, tìm được theo ghi chú, có ghi nhật ký.
  const put = (body, headers = owner, number = phone) => call('PUT', `/pos/admin/customers/${number}`, { body, headers });
  assert.equal((await put({ note: 'x' }, staff)).status, 403);
  assert.equal((await put({ note: 'x' }, owner, '0100000001')).status, 404);
  assert.equal((await put({ name: `Chị ${tag}`, note: `không hành ${tag}` })).status, 200);
  const [renamed] = (await get(`?q=${encodeURIComponent(`hành ${tag}`)}`)).body.data;
  assert.equal(renamed.name, `Chị ${tag}`);
  assert.equal(renamed.note, `không hành ${tag}`);
  await put({ name: '', note: '' });
  assert.equal((await get(`?q=${phone}`)).body.data[0].name, `Anh ${tag}`);
  const log = (await call('GET', '/pos/admin/activity', { headers: owner })).body.data;
  assert.ok(log.some((e) => e.kind === 'customer' && e.message.includes(phone)));
  assert.equal((await get(`?q=${encodeURIComponent(`Anh ${tag}`)}&sort=debt`)).body.data[0].phone, phone);
  assert.equal((await get('?q=%25')).body.data.length, 0);
  assert.equal((await get('?sort=x')).status, 400);
  assert.equal((await get('', staff)).status, 403);
});
