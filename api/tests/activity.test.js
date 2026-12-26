// Nhật ký hoạt động: đổi giá, hủy đơn, bỏ món, cài đặt đều để lại dấu vết kèm người làm.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');
const { itemChanges, settingsChanges } = require('../src/services/activityService');

after(closeDb);

test('chỉ ghi những gì thật sự đổi', () => {
  const dish = { name: 'Cơm bì', price: 22000, is_hidden: false };
  assert.deepEqual(itemChanges('món', dish, { ...dish }), []);
  assert.deepEqual(itemChanges('món', dish, { ...dish, price: 25000 }), [
    { kind: 'price', message: 'Đổi giá món Cơm bì: 22.000 đ → 25.000 đ' },
  ]);
  const s = { open_time: '05:00', close_time: '14:00', online_mode: 'auto', qr_image_url: null };
  assert.deepEqual(settingsChanges(s, { ...s }), []);
  assert.deepEqual(settingsChanges(s, { ...s, qr_image_url: 'https://x/qr.png' }), ['Đổi ảnh QR ngân hàng']);
});

test('nhật ký trong ngày', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = async (path, body, headers = owner) => (await call('POST', path, { body, headers })).body.data;
  const category = await post('/pos/admin/categories', { name: `Nhật ký ${tag}` });
  const product = await post('/pos/admin/products', { category_id: Number(category.id), name: `Cơm NK ${tag}`, price: 30000 });
  await call('PATCH', `/pos/admin/products/${product.id}`, { body: { price: 35000 }, headers: owner });

  const table = await post('/pos/admin/tables', { name: `NK-${tag}` });
  const opened = await post(`/pos/tables/${table.id}/items`,
    { request_id: randomUUID(), items: [{ product_id: Number(product.id), quantity: 2 }] }, staff);
  await call('DELETE', `/pos/tables/${table.id}/items/${opened.order.items[0].id}`, { headers: staff });

  const sold = await post('/pos/orders',
    { request_id: randomUUID(), items: [{ product_id: Number(product.id), quantity: 1 }], cash_received: 35000 }, staff);
  await post(`/pos/orders/${sold.order_code}/cancel`, { reason: `Nhầm ${tag}` });

  assert.equal((await call('GET', '/pos/admin/activity', { headers: staff })).status, 403);
  const log = (await call('GET', '/pos/admin/activity', { headers: owner })).body.data;
  const find = (text) => log.find((e) => e.message.includes(text));
  assert.equal(find(`Đổi giá món Cơm NK ${tag}: 30.000 đ → 35.000 đ`)?.kind, 'price', JSON.stringify(log.slice(0, 8)));
  assert.equal(find(`Bỏ 2 × Cơm NK ${tag} (70.000 đ) khỏi NK-${tag}`)?.kind, 'remove');
  assert.equal(find(`Lý do: Nhầm ${tag}`)?.message.includes('đã thu tiền'), true);
  assert.match(find(`Lý do: Nhầm ${tag}`).actor, /@example\.com$/);
  // Đơn bàn tự hủy vì bỏ hết món không hiện thành dòng hủy đơn riêng.
  assert.equal(log.some((e) => e.kind === 'cancel' && e.message.includes(opened.order.order_code)), false);
});
