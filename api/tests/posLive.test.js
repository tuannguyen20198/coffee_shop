// Kênh báo tin cho quầy: khách đặt online là quầy được báo ngay; chỉ người của quán nối được.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID, randomInt } = require('node:crypto');
const WebSocket = require('ws');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);

// Nối kênh, gửi vé; trả hàm chờ tin kế tiếp và lời hứa mã đóng kênh.
function open(t, url, token) {
  const ws = new WebSocket(url);
  t.after(() => ws.terminate());
  const queue = [];
  let wake;
  ws.on('message', (m) => { queue.push(JSON.parse(m).type); wake?.(); });
  const closed = new Promise((resolve) => ws.on('close', resolve));
  ws.on('open', () => ws.send(token));
  const next = async (ms = 2000) => {
    if (!queue.length) await Promise.race([new Promise((r) => { wake = r; }), new Promise((r) => setTimeout(r, ms))]);
    return queue.shift();
  };
  return { next, closed };
}

test('đặt online → quầy được báo ngay; khách và vé sai bị đóng kênh', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const token = async (role) => auth(await newCustomer(0, role)).authorization.slice('Bearer '.length);
  const url = `${call.wsBase}/pos/live`;
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers) => call('POST', path, { body, headers });

  assert.equal(await open(t, url, 've-sai').closed, 4401);
  assert.equal(await open(t, url, await token('customer')).closed, 4403);

  await call('PUT', '/pos/admin/settings', { body: { open_time: '00:00', close_time: '23:59', online_mode: 'open' }, headers: owner });
  const category = (await post('/pos/admin/categories', { name: `Live ${tag}` }, owner)).body.data;
  const product = (await post('/pos/admin/products', { category_id: Number(category.id), name: `Cơm live ${tag}`, price: 30000 }, owner)).body.data;
  const staff = open(t, url, await token('staff'));
  assert.equal(await staff.next(), 'pos_changed'); // tin lúc mới nối

  const items = [{ product_id: Number(product.id), quantity: 1 }];
  await post('/shop/quote', { items }); // xem giá không phải thay đổi
  assert.equal(await staff.next(300), undefined);
  const order = await post('/shop/orders', {
    request_id: randomUUID(), customer_name: 'Lan', phone: `09${String(randomInt(0, 1e8)).padStart(8, '0')}`,
    pickup_time: '23:59', items,
  });
  assert.equal(order.status, 201);
  assert.equal(await staff.next(), 'pos_changed');
});
