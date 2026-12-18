// Việc 8, 9 — tạm tính và đặt đơn, gọi thật vào database thử (dữ liệu mẫu).
// Mỗi test tự tạo một khách mới để chạy lại nhiều lần vẫn ra cùng kết quả.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const db = require('../src/repositories/db');
const pointRepository = require('../src/repositories/pointRepository');
const { startServer, dbSkip, closeDb, newCustomer, tomorrowAt8, cart } = require('./helpers');

after(closeDb);

async function countRows(userId) {
  const { rows } = await db.query(
    `SELECT (SELECT count(*) FROM orders WHERE user_id = $1) AS orders,
            (SELECT count(*) FROM order_items i JOIN orders o ON o.id = i.order_id WHERE o.user_id = $1) AS items,
            (SELECT count(*) FROM point_history WHERE user_id = $1) AS points`,
    [userId],
  );
  return rows[0];
}

test('đặt đơn: 201, tiền server tự tính, gửi lại cùng mã thì trả đúng đơn cũ (200)', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const userId = await newCustomer();
  const headers = { 'x-user-id': String(userId) };
  const body = cart({ voucher_code: 'giam20k', note: 'ít ngọt giúp em' });

  const first = await call('POST', '/orders', { body, headers });
  assert.equal(first.status, 201, JSON.stringify(first.body));
  const o = first.body.data;
  assert.match(o.order_code, /^CPG-\d{4,}$/);
  assert.equal(o.status, 'placed');
  assert.equal(o.payment_status, 'not_required');
  assert.deepEqual(o.items.map((i) => [i.unit_price, i.quantity, i.line_total]), [[35000, 2, 70000], [35000, 1, 35000]]);
  assert.deepEqual([o.subtotal, o.voucher_code, o.voucher_discount, o.total], [105000, 'GIAM20K', 20000, 85000]);
  assert.equal(o.pickup_at, body.pickup_at);
  assert.equal(o.note, 'ít ngọt giúp em');

  const again = await call('POST', '/orders', { body, headers });
  assert.equal(again.status, 200);
  assert.deepEqual(again.body.data, o);
  assert.deepEqual(await countRows(userId), { orders: 1, items: 2, points: 0 });

  const changed = await call('POST', '/orders', { body: { ...body, note: 'khác' }, headers });
  assert.equal(changed.status, 409);
  assert.equal(changed.body.error.code, 'REQUEST_ID_REUSED');
});

test('mã yêu cầu gửi bằng header Idempotency-Key', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const userId = await newCustomer();
  const key = randomUUID();
  const { request_id, ...body } = cart({ payment_method: 'vietqr' });
  const headers = { 'x-user-id': String(userId), 'idempotency-key': key };
  const first = await call('POST', '/orders', { body, headers });
  assert.equal(first.status, 201);
  assert.equal(first.body.data.payment_status, 'unpaid');
  assert.ok(first.body.data.payment_deadline);
  assert.deepEqual(first.body.data.vietqr, { amount: 105000, transfer_content: first.body.data.order_code });
  const again = await call('POST', '/orders', { body, headers });
  assert.equal(again.status, 200);
  const { rows } = await db.query('SELECT request_id FROM orders WHERE user_id = $1', [userId]);
  assert.deepEqual(rows, [{ request_id: key }]);
});

test('dùng điểm: trừ tiền và ghi sổ điểm trong cùng giao dịch', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const userId = await newCustomer(10);
  const res = await call('POST', '/orders', { body: cart({ points_to_use: 4 }), headers: { 'x-user-id': String(userId) } });
  assert.equal(res.status, 201);
  assert.deepEqual([res.body.data.points_used, res.body.data.points_discount, res.body.data.total], [4, 4000, 101000]);
  assert.equal(await pointRepository.getBalance(userId), 6);
});

test('lỗi giữa chừng (sau khi đã ghi đơn và món) → không ghi gì', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const userId = await newCustomer(10);
  const before = await countRows(userId);
  const original = pointRepository.insert;
  pointRepository.insert = async () => { throw new Error('giả lỗi khi ghi sổ điểm'); };
  t.after(() => { pointRepository.insert = original; });
  const errLog = console.error;
  console.error = () => {};
  t.after(() => { console.error = errLog; });

  const res = await call('POST', '/orders', { body: cart({ points_to_use: 4 }), headers: { 'x-user-id': String(userId) } });
  assert.equal(res.status, 500);
  assert.equal(res.body.error.code, 'INTERNAL_ERROR');
  assert.deepEqual(await countRows(userId), before);
});

test('các ca sai không tạo đơn và trả đúng mã lỗi', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const userId = await newCustomer();
  const headers = { 'x-user-id': String(userId) };
  const post = (extra) => call('POST', '/orders', { body: cart(extra), headers });
  const expect = async (res, status, codeName, reason) => {
    assert.equal(res.status, status, JSON.stringify(res.body));
    assert.equal(res.body.error.code, codeName);
    assert.equal(typeof res.body.error.message, 'string');
    if (reason) assert.equal(res.body.error.details.reason, reason);
  };

  await expect(await post({ items: [{ product_id: 7, option_ids: [], quantity: 1 }] }), 409, 'PRODUCT_UNAVAILABLE');
  await expect(await post({ items: [{ product_id: 4, option_ids: [28, 26], quantity: 1 }] }), 400, 'OPTION_INVALID');
  await expect(await post({ items: [{ product_id: 4, option_ids: [28, 26, 31], quantity: 21 }] }), 400, 'VALIDATION_FAILED');
  await expect(await post({ pickup_at: tomorrowAt8().replace('08:00', '22:00') }), 400, 'PICKUP_TIME_INVALID');
  await expect(await post({ voucher_code: 'KHONGCO' }), 409, 'VOUCHER_INVALID', 'not_found');
  await expect(await post({ voucher_code: 'HETHAN10' }), 409, 'VOUCHER_INVALID', 'expired');
  await expect(await post({ voucher_code: 'HETLUOT' }), 409, 'VOUCHER_INVALID', 'used_up');
  await expect(await post({ points_to_use: 1 }), 409, 'POINTS_NOT_ENOUGH');
  assert.deepEqual(await countRows(userId), { orders: 0, items: 0, points: 0 });

  await expect(await call('POST', '/orders', { body: cart() }), 401, 'UNAUTHENTICATED');
  await expect(await call('POST', '/orders', { body: cart(), headers: { 'x-user-id': '999999' } }), 401, 'UNAUTHENTICATED');
});

test('tạm tính: trả tiền, không tạo đơn', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const userId = await newCustomer();
  const { items } = cart();
  const res = await call('POST', '/orders/quote', { body: { items, voucher_code: 'GIAM20K' }, headers: { 'x-user-id': String(userId) } });
  assert.equal(res.status, 200);
  assert.deepEqual([res.body.data.subtotal, res.body.data.voucher_discount, res.body.data.total], [105000, 20000, 85000]);
  assert.deepEqual(await countRows(userId), { orders: 0, items: 0, points: 0 });
});
