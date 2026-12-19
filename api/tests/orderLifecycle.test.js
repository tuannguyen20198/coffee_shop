// Việc 10, 11, 12, 14, 22 — lịch sử, xem, hủy, giao, đang pha / xong.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { checkTransition, checkCancellable } = require('../src/services/orderLifecycleService');
const pointRepository = require('../src/repositories/pointRepository');
const { startServer, dbSkip, closeDb, newCustomer, cart, auth } = require('./helpers');

after(closeDb);

const errCode = (fn) => { try { return fn(); } catch (e) { return e.code; } };

test('luật đổi trạng thái: chỉ placed → preparing → ready; gửi lại trạng thái đang có thì không đổi', () => {
  const cash = (status) => ({ status, payment_method: 'cash', paid_at: null });
  assert.equal(checkTransition(cash('placed'), 'preparing'), 'ok');
  assert.equal(checkTransition(cash('preparing'), 'ready'), 'ok');
  assert.equal(checkTransition(cash('ready'), 'ready'), 'same');
  for (const [from, to] of [['placed', 'ready'], ['ready', 'preparing'], ['cancelled', 'preparing'], ['picked_up', 'ready']]) {
    assert.equal(errCode(() => checkTransition(cash(from), to)), 'STATUS_TRANSITION_INVALID', `${from} → ${to}`);
  }
  const unpaid = { status: 'placed', payment_method: 'vietqr', paid_at: null };
  assert.equal(errCode(() => checkTransition(unpaid, 'preparing')), 'PAYMENT_PENDING');
  assert.equal(checkTransition({ ...unpaid, paid_at: new Date() }, 'preparing'), 'ok');
});

test('luật hủy của khách', () => {
  assert.equal(checkCancellable({ status: 'placed' }), 'ok');
  assert.equal(checkCancellable({ status: 'cancelled' }), 'same');
  assert.equal(errCode(() => checkCancellable({ status: 'preparing' })), 'ORDER_ALREADY_PREPARING');
  assert.equal(errCode(() => checkCancellable({ status: 'ready' })), 'ORDER_ALREADY_PREPARING');
  assert.equal(errCode(() => checkCancellable({ status: 'picked_up' })), 'ORDER_NOT_CANCELLABLE');
});

async function setup(t) {
  const call = await startServer(t);
  const customer = await newCustomer(10);
  const staff = await newCustomer(0, 'staff');
  const as = (id) => ({ ...auth(id) });
  const place = async (extra) => {
    const res = await call('POST', '/orders', { body: cart(extra), headers: as(customer) });
    assert.equal(res.status, 201, JSON.stringify(res.body));
    return res.body.data.order_code;
  };
  return { call, customer, staff, as, place };
}

test('lịch sử đơn và xem một đơn; đơn người khác là 404', { skip: dbSkip }, async (t) => {
  const { call, customer, staff, as, place } = await setup(t);
  const first = await place();
  const second = await place({ payment_method: 'vietqr' });

  const list = await call('GET', '/orders', { headers: as(customer) });
  assert.equal(list.status, 200);
  assert.deepEqual(list.body.data.map((o) => o.order_code), [second, first]);
  assert.deepEqual(Object.keys(list.body.data[0]).sort(),
    ['created_at', 'item_count', 'order_code', 'payment_status', 'pickup_at', 'status', 'total']);
  assert.equal(list.body.data[0].item_count, 3);
  assert.equal(list.body.data[0].payment_status, 'unpaid');

  const own = await call('GET', `/orders/${first}`, { headers: as(customer) });
  assert.equal(own.status, 200);
  assert.equal(own.body.data.total, 105000);

  const stranger = await newCustomer();
  const other = await call('GET', `/orders/${first}`, { headers: as(stranger) });
  assert.equal(other.status, 404);
  assert.equal(other.body.error.code, 'ORDER_NOT_FOUND');
  assert.equal((await call('GET', `/orders/${first}`, { headers: as(staff) })).status, 200);
  assert.equal((await call('GET', '/orders/CPG-999999', { headers: as(customer) })).body.error.code, 'ORDER_NOT_FOUND');
  assert.equal((await call('GET', '/orders/%27%20OR%201=1', { headers: as(customer) })).body.error.code, 'ORDER_NOT_FOUND');
  assert.deepEqual((await call('GET', '/orders', { headers: as(stranger) })).body, {
    data: [], meta: { page: 1, per_page: 20, total: 0, has_next: false },
  });
});

test('hủy đơn: trả lại điểm, hủy lại vẫn vậy, người khác không hủy được', { skip: dbSkip }, async (t) => {
  const { call, customer, as, place } = await setup(t);
  const code = await place({ points_to_use: 4 });
  assert.equal(await pointRepository.getBalance(customer), 6);

  const stranger = await newCustomer();
  assert.equal((await call('POST', `/orders/${code}/cancel`, { headers: as(stranger) })).status, 404);

  const res = await call('POST', `/orders/${code}/cancel`, { headers: as(customer) });
  assert.equal(res.status, 200);
  assert.equal(res.body.data.status, 'cancelled');
  assert.equal(res.body.data.cancel_reason, 'customer');
  assert.equal(await pointRepository.getBalance(customer), 10);

  const again = await call('POST', `/orders/${code}/cancel`, { headers: as(customer) });
  assert.equal(again.status, 200);
  assert.equal(again.body.data.status, 'cancelled');
  assert.equal(await pointRepository.getBalance(customer), 10, 'không trả điểm hai lần');
});

test('đang pha → xong → giao; các bước sai bị chặn', { skip: dbSkip }, async (t) => {
  const { call, customer, staff, as, place } = await setup(t);
  const code = await place();
  const status = (s) => call('POST', `/orders/${code}/status`, { body: { status: s }, headers: as(staff) });

  assert.equal((await status('ready')).body.error.code, 'STATUS_TRANSITION_INVALID');
  assert.equal((await status('preparing')).body.data.status, 'preparing');
  const cancel = await call('POST', `/orders/${code}/cancel`, { headers: as(customer) });
  assert.equal(cancel.status, 409);
  assert.equal(cancel.body.error.code, 'ORDER_ALREADY_PREPARING');
  assert.equal((await status('ready')).body.data.status, 'ready');
  const sameAgain = await status('ready');
  assert.equal(sameAgain.status, 200);
  assert.equal(sameAgain.body.data.status, 'ready');
  const back = await status('preparing');
  assert.equal(back.status, 409);
  assert.deepEqual(back.body.error.details, { from: 'ready', to: 'preparing' });

  const pickup = await call('POST', `/orders/${code}/pickup`, { headers: as(staff) });
  assert.equal(pickup.status, 200);
  assert.equal(pickup.body.data.status, 'picked_up');
  assert.equal(pickup.body.data.already_picked_up, false);
  assert.ok(pickup.body.data.picked_up_at);
  const pickupAgain = await call('POST', `/orders/${code}/pickup`, { headers: as(staff) });
  assert.equal(pickupAgain.body.data.already_picked_up, true);
  assert.equal(pickupAgain.body.data.picked_up_at, pickup.body.data.picked_up_at, 'chỉ ghi một lần');
  assert.equal((await call('POST', `/orders/${code}/cancel`, { headers: as(customer) })).body.error.code, 'ORDER_NOT_CANCELLABLE');
});

test('VietQR chưa trả: không pha, không giao; đơn đã hủy: không giao', { skip: dbSkip }, async (t) => {
  const { call, customer, staff, as, place } = await setup(t);
  const qr = await place({ payment_method: 'vietqr' });
  assert.equal((await call('POST', `/orders/${qr}/status`, { body: { status: 'preparing' }, headers: as(staff) })).body.error.code, 'PAYMENT_PENDING');
  assert.equal((await call('POST', `/orders/${qr}/pickup`, { headers: as(staff) })).body.error.code, 'PAYMENT_PENDING');

  await call('POST', `/orders/${qr}/cancel`, { headers: as(customer) });
  const res = await call('POST', `/orders/${qr}/pickup`, { headers: as(staff) });
  assert.equal(res.status, 409);
  assert.equal(res.body.error.code, 'ORDER_CANCELLED');
});

test('dữ liệu gửi lên sai khi đổi trạng thái, hủy, giao', { skip: dbSkip }, async (t) => {
  const { call, customer, staff, as, place } = await setup(t);
  const code = await place();
  for (const body of [{}, { status: 'picked_up' }, { status: 'ready', note: 'x' }]) {
    const res = await call('POST', `/orders/${code}/status`, { body, headers: as(staff) });
    assert.equal(res.status, 400);
    assert.equal(res.body.error.code, 'VALIDATION_FAILED');
  }
  assert.equal((await call('POST', `/orders/${code}/cancel`, { body: { reason: 'x' }, headers: as(customer) })).status, 400);
  assert.equal((await call('POST', `/orders/${code}/cancel`)).status, 401);
});
