// Đặt món online: không đăng nhập, giờ lấy, tra đơn, quán xử lý và thu tiền.
const { test, after, beforeEach } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID, randomInt } = require('node:crypto');
const { pickupSlots, pickupAllowed, deliveryFee } = require('../src/services/settingsService');
const { limiters } = require('../src/services/onlineService');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);
beforeEach(() => Object.values(limiters).forEach((l) => l.reset()));

const at = (vnTime) => new Date(`2026-12-26T${vnTime}:00+07:00`);
const day = { open_time: '05:00', close_time: '14:00', online_mode: 'auto' };

test('giờ lấy: cách ít nhất 15 phút, chia 15 phút, trong giờ mở cửa', () => {
  assert.deepEqual(pickupSlots(day, at('13:20')), ['13:45', '14:00']);
  assert.equal(pickupSlots(day, at('05:00'))[0], '05:15');
  assert.deepEqual(pickupSlots(day, at('13:50')), []);
  assert.deepEqual(pickupSlots({ ...day, online_mode: 'closed' }, at('10:00')), []);
  assert.equal(pickupSlots({ ...day, online_mode: 'open' }, at('20:00'))[0], '20:15');
  assert.equal(pickupAllowed(day, at('10:00'), '10:30'), true);
  assert.equal(pickupAllowed(day, at('10:00'), '09:00'), false);
  assert.equal(pickupAllowed(day, at('10:00'), '14:15'), false);
});

test('đặt online → tra đơn → quán làm và thu tiền; không đăng nhập', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers) => call('POST', path, { body, headers });
  const settings = (online_mode) => call('PUT', '/pos/admin/settings', {
    body: { open_time: '00:00', close_time: '23:59', online_mode }, headers: owner,
  });
  const category = (await post('/pos/admin/categories', { name: `Web ${tag}` }, owner)).body.data;
  const product = (await post('/pos/admin/products', { category_id: Number(category.id), name: `Cơm web ${tag}`, price: 30000 }, owner)).body.data;
  const phone = `09${String(randomInt(0, 1e8)).padStart(8, '0')}`;
  const order = () => ({
    request_id: randomUUID(), customer_name: 'Lan', phone, pickup_time: '23:59',
    items: [{ product_id: Number(product.id), quantity: 2 }],
  });

  await settings('closed');
  assert.equal((await post('/shop/orders', order())).body.error.code, 'SHOP_CLOSED');
  assert.equal((await call('GET', '/shop/menu')).body.data.accepting_online, false);
  await settings('open');

  const body = order();
  const made = await post('/shop/orders', body);
  assert.equal(made.status, 201, JSON.stringify(made.body));
  assert.equal(made.body.data.total, 60000);
  assert.equal(made.body.data.status, 'pending');
  assert.equal((await post('/shop/orders', body)).status, 200);
  assert.equal((await post('/shop/orders', { ...order(), phone: '123' })).status, 400);

  const code = made.body.data.order_code;
  assert.equal((await post('/shop/orders/lookup', { order_code: code, phone: '0900000000' })).status, 404);
  assert.equal((await post('/shop/orders/lookup', { order_code: code, phone })).body.data.progress, 'new');

  assert.equal((await call('GET', '/pos/online-orders')).status, 401);
  const open = (await call('GET', '/pos/online-orders', { headers: staff })).body.data;
  assert.equal(open.find((o) => o.order_code === code).customer_phone, phone);

  const report = async () => (await call('GET', '/pos/reports/day', { headers: owner })).body.data;
  const before = await report();
  assert.equal((await post(`/pos/online-orders/${code}/advance`, { progress: 'ready' }, staff)).body.data.progress, 'ready');
  const paid = await post(`/pos/online-orders/${code}/collect`, { payment_method: 'vietqr' }, staff);
  assert.equal(paid.body.data.status, 'paid', JSON.stringify(paid.body));
  assert.equal((await report()).online_revenue - before.online_revenue, 60000);
  assert.equal((await post(`/pos/online-orders/${code}/collect`, { payment_method: 'cash' }, staff)).body.error.code, 'ORDER_NOT_OPEN');

  // Tối đa 3 đơn chưa lấy cho một số điện thoại; quán từ chối thì đặt lại được.
  const codes = [];
  for (let i = 0; i < 3; i++) codes.push((await post('/shop/orders', order())).body.data.order_code);
  assert.equal((await post('/shop/orders', order())).body.error.code, 'TOO_MANY_OPEN_ORDERS');
  const cancelled = await post(`/pos/online-orders/${codes[0]}/cancel`, { reason: 'gọi không được' }, staff);
  assert.equal(cancelled.body.data.status, 'cancelled', JSON.stringify(cancelled.body));
  assert.equal((await post('/shop/orders', order())).status, 201);
});

test('phí giao: miễn phí khi tiền món đạt mức', () => {
  const s = { delivery_fee: 10000, free_delivery_from: 100000 };
  assert.equal(deliveryFee(s, 99000), 10000);
  assert.equal(deliveryFee(s, 100000), 0);
  assert.equal(deliveryFee({ ...s, free_delivery_from: null }, 500000), 10000);
});

test('giao tận nơi: server tính phí, có bước đang giao', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers) => call('POST', path, { body, headers });
  const settings = (delivery) => call('PUT', '/pos/admin/settings', {
    body: { open_time: '00:00', close_time: '23:59', online_mode: 'open', ...delivery }, headers: owner,
  });
  const category = (await post('/pos/admin/categories', { name: `Giao ${tag}` }, owner)).body.data;
  const product = (await post('/pos/admin/products', { category_id: Number(category.id), name: `Cơm giao ${tag}`, price: 30000 }, owner)).body.data;
  const items = (quantity) => [{ product_id: Number(product.id), quantity }];
  const phone = `09${String(randomInt(0, 1e8)).padStart(8, '0')}`;
  const order = (extra) => ({
    request_id: randomUUID(), customer_name: 'Lan', phone, pickup_time: '23:59', items: items(2), ...extra,
  });
  const address = '12 Lê Lợi';

  await settings({ delivery_enabled: false });
  assert.equal((await post('/shop/orders', order({ delivery_address: address }))).body.error.code, 'DELIVERY_UNAVAILABLE');
  await settings({ delivery_enabled: true, delivery_fee: 10000, free_delivery_from: 90000 });
  // Lưu cài đặt không kèm ô giao hàng thì giữ nguyên.
  assert.equal((await settings()).body.data.delivery_fee, 10000);

  const quote = async (quantity, delivery) => (await post('/shop/quote', { items: items(quantity), delivery })).body.data;
  assert.deepEqual([(await quote(2, true)).delivery_fee, (await quote(2, true)).total], [10000, 70000]);
  assert.equal((await quote(3, true)).delivery_fee, 0);
  assert.equal((await quote(2, false)).total, 60000);

  assert.equal((await post('/shop/orders', order({ delivery_address: address, expected_total: 60000 }))).body.error.code, 'TOTAL_CHANGED');
  const made = await post('/shop/orders', order({ delivery_address: address, expected_total: 70000 }));
  assert.equal(made.status, 201, JSON.stringify(made.body));
  assert.equal(made.body.data.total, 70000);
  assert.equal(made.body.data.delivery_address, address);

  const advance = (code, progress) => post(`/pos/online-orders/${code}/advance`, { progress }, staff);
  const code = made.body.data.order_code;
  assert.equal((await advance(code, 'delivering')).body.data.progress, 'delivering');
  const pickup = (await post('/shop/orders', order())).body.data;
  assert.equal(pickup.total, 60000);
  assert.equal((await advance(pickup.order_code, 'delivering')).status, 409);

  const report = async () => (await call('GET', '/pos/reports/day', { headers: owner })).body.data;
  const before = await report();
  await post(`/pos/online-orders/${code}/collect`, { payment_method: 'cash' }, staff);
  const after_ = await report();
  assert.equal(after_.revenue - before.revenue, 70000);
  assert.equal(after_.delivery_total - before.delivery_total, 10000);
  await settings({ delivery_enabled: false, delivery_fee: 0, free_delivery_from: null });
});

test('tìm đơn theo số điện thoại, mã đơn, tên; chỉ người của quán', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers) => call('POST', path, { body, headers });
  await call('PUT', '/pos/admin/settings', { body: { open_time: '00:00', close_time: '23:59', online_mode: 'open' }, headers: owner });
  const category = (await post('/pos/admin/categories', { name: `Tìm ${tag}` }, owner)).body.data;
  const product = (await post('/pos/admin/products', { category_id: Number(category.id), name: `Cơm tìm ${tag}`, price: 30000 }, owner)).body.data;
  const phone = `09${String(randomInt(0, 1e8)).padStart(8, '0')}`;
  const made = (await post('/shop/orders', {
    request_id: randomUUID(), customer_name: `Khách ${tag}`, phone, pickup_time: '23:59',
    items: [{ product_id: Number(product.id), quantity: 1 }],
  })).body.data;

  const search = (q, headers = staff) => call('GET', `/pos/orders/search?q=${encodeURIComponent(q)}`, { headers });
  const codes = async (q) => (await search(q)).body.data.map((o) => o.order_code);
  assert.deepEqual(await codes(phone.slice(-7)), [made.order_code]);
  assert.deepEqual(await codes(`khách ${tag}`), [made.order_code]);
  assert.ok((await codes(made.order_code.toLowerCase())).includes(made.order_code));
  assert.deepEqual(await codes('%%%'), []);
  assert.equal((await search('09')).status, 400);
  assert.equal((await search(phone, {})).status, 401);
  await post(`/pos/online-orders/${made.order_code}/cancel`, { reason: 'dọn test' }, staff);
});

test('giao theo khu: phải chọn khu, phí theo khu, đủ mức thì miễn phí', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers = owner) => call('POST', path, { body, headers });
  const settings = (delivery) => call('PUT', '/pos/admin/settings', {
    body: { open_time: '00:00', close_time: '23:59', online_mode: 'open', ...delivery }, headers: owner,
  });
  await settings({ delivery_enabled: true, delivery_fee: 10000, free_delivery_from: 90000 });
  const category = (await post('/pos/admin/categories', { name: `Khu ${tag}` })).body.data;
  const product = (await post('/pos/admin/products', { category_id: Number(category.id), name: `Cơm khu ${tag}`, price: 30000 })).body.data;
  const zone = (await post('/pos/admin/zones', { name: `Xa ${tag}`, fee: 25000 })).body.data;
  const items = (quantity) => [{ product_id: Number(product.id), quantity }];
  const quote = async (quantity, extra) => (await post('/shop/quote', { items: items(quantity), delivery: true, ...extra }, {})).body;

  assert.equal((await quote(1)).error.code, 'ZONE_REQUIRED');
  assert.equal((await quote(1, { zone_id: 999999 })).error.code, 'ZONE_REQUIRED');
  assert.equal((await quote(1, { zone_id: Number(zone.id) })).data.total, 55000);
  assert.equal((await quote(3, { zone_id: Number(zone.id) })).data.delivery_fee, 0);
  assert.ok((await call('GET', '/shop/menu')).body.data.delivery.zones.some((z) => z.name === `Xa ${tag}`));

  const phone = `09${String(randomInt(0, 1e8)).padStart(8, '0')}`;
  const made = await post('/shop/orders', {
    request_id: randomUUID(), customer_name: 'Lan', phone, pickup_time: '23:59', items: items(1),
    delivery_address: '5 Hai Bà Trưng', zone_id: Number(zone.id), expected_total: 55000,
  }, {});
  assert.equal(made.body.data.delivery_zone, `Xa ${tag}`, JSON.stringify(made.body));

  // Ẩn hết khu của test thì quay lại phí đồng giá.
  await call('PATCH', `/pos/admin/zones/${zone.id}`, { body: { is_hidden: true }, headers: owner });
  assert.equal((await quote(1)).data.delivery_fee, 10000);
  await settings({ delivery_enabled: false, delivery_fee: 0, free_delivery_from: null });
});
