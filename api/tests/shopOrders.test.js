// Việc 24 — đơn của quán chưa giao (màn "Đơn của quán" của nhân viên).
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { startServer, dbSkip, closeDb, newCustomer, cart, auth } = require('./helpers');

after(closeDb);

test('chưa đăng nhập → 401 (không cần database)', async (t) => {
  const call = await startServer(t);
  const res = await call('GET', '/staff/orders');
  assert.equal(res.status, 401);
  assert.equal(res.body.error.code, 'UNAUTHENTICATED');
});

test('đơn của quán: chỉ đơn chưa giao, giờ lấy sớm trước, có món; khách bị 403', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer();
  const bao = await newCustomer();
  const staff = await newCustomer(0, 'staff');
  const owner = await newCustomer(0, 'owner');
  const place = async (id, extra) => {
    const res = await call('POST', '/orders', { body: cart(extra), headers: auth(id) });
    assert.equal(res.status, 201, JSON.stringify(res.body));
    return res.body.data.order_code;
  };
  const day = cart().pickup_at.slice(0, 11); // "YYYY-MM-DDT" của ngày mai
  const late = await place(lan, { pickup_at: `${day}09:30:00+07:00`, note: 'Ít ngọt' });
  const early = await place(bao, { pickup_at: `${day}07:15:00+07:00`, payment_method: 'vietqr' });
  const picked = await place(lan);
  const cancelled = await place(bao);
  await call('POST', `/orders/${picked}/pickup`, { body: {}, headers: auth(staff) });
  await call('POST', `/orders/${cancelled}/cancel`, { body: {}, headers: auth(bao) });
  await call('POST', `/orders/${late}/status`, { body: { status: 'preparing' }, headers: auth(staff) });

  const res = await call('GET', '/staff/orders', { headers: auth(staff) });
  assert.equal(res.status, 200);
  const codes = res.body.data.map((o) => o.order_code);
  assert.ok(!codes.includes(picked), 'đơn đã giao không hiện');
  assert.ok(!codes.includes(cancelled), 'đơn đã hủy không hiện');
  assert.ok(codes.indexOf(early) < codes.indexOf(late), 'giờ lấy sớm hơn đứng trước');
  for (const o of res.body.data) assert.ok(['placed', 'preparing', 'ready'].includes(o.status));

  const lanOrder = res.body.data.find((o) => o.order_code === late);
  assert.deepEqual(lanOrder, {
    order_code: late,
    status: 'preparing',
    payment_method: 'cash',
    payment_status: 'not_required',
    pickup_at: `${day}09:30:00+07:00`,
    items: [
      { product_name: 'Cà phê muối', options: lanOrder.items[0].options, quantity: 2 },
      { product_name: 'Bánh tiramisu', options: [], quantity: 1 },
    ],
    note: 'Ít ngọt',
    created_at: lanOrder.created_at,
  });
  assert.deepEqual(lanOrder.items[0].options.map((o) => Object.keys(o).sort()), [['group', 'name'], ['group', 'name'], ['group', 'name']]);
  assert.equal(res.body.data.find((o) => o.order_code === early).payment_status, 'unpaid');

  // Chủ quán xem được; khách bị chặn; ô lạ bị từ chối.
  assert.equal((await call('GET', '/staff/orders', { headers: auth(owner) })).status, 200);
  const asCustomer = await call('GET', '/staff/orders', { headers: auth(lan) });
  assert.equal(asCustomer.status, 403);
  assert.equal(asCustomer.body.error.code, 'FORBIDDEN');
  const odd = await call('GET', '/staff/orders?status=ready', { headers: auth(staff) });
  assert.equal(odd.status, 400);
  assert.equal(odd.body.error.code, 'VALIDATION_FAILED');
});
