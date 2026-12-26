// Quyền theo chức năng của nhân viên và dữ liệu trước / sau trong nhật ký.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const db = require('../src/repositories/db');
const { changes } = require('../src/services/auditDiff');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);

test('so trước sau: chỉ ô khác nhau, tiền và có/không viết bằng tiếng Việt', () => {
  assert.deepEqual(changes({ id: 1, price: 30000, is_hidden: false }, { id: 1, price: 35000, is_hidden: false }),
    [{ label: 'Giá', before: '30.000 đ', after: '35.000 đ' }]);
  assert.deepEqual(changes(null, { name: 'Trà' }), [{ label: 'Tên', before: '—', after: 'Trà' }]);
  assert.deepEqual(changes(null, null), []);
});

test('nhân viên chỉ làm được việc đã cấp, đổi quyền có hiệu lực ngay', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const tag = randomUUID().slice(0, 8);
  const email = `nv-${tag}@example.com`;
  const added = await call('POST', '/pos/admin/staff', { body: { email }, headers: owner });
  assert.equal(added.status, 201, JSON.stringify(added.body));
  assert.deepEqual(added.body.data.permissions, ['kitchen', 'online', 'sell', 'shift', 'tables']);
  const staffId = Number(added.body.data.id);
  const staff = auth(staffId);

  const status = async (path, headers = staff) => (await call('GET', path, { headers })).status;
  assert.equal(await status('/pos/tables'), 200);
  assert.equal(await status('/pos/reports/day'), 403);
  assert.equal(await status('/pos/admin/customers'), 403);
  assert.equal(await status('/pos/admin/permissions'), 403);
  const debtSale = await call('POST', '/pos/orders', {
    headers: staff,
    body: {
      request_id: randomUUID(), items: [{ product_id: 1, quantity: 1 }], payment_method: 'debt',
      customer_name: 'A', phone: '0900000000',
    },
  });
  assert.equal(debtSale.status, 403);

  const set = (permissions, headers = owner) => call('PUT', `/pos/admin/staff/${staffId}/permissions`, { body: { permissions }, headers });
  assert.equal((await set(['reports'], staff)).status, 403);
  assert.equal((await set(['bay'])).status, 400);
  assert.equal((await set(['reports', 'menu'])).status, 200);
  assert.equal(await status('/pos/reports/day'), 200);
  assert.equal(await status('/pos/tables'), 403);
  assert.deepEqual((await call('GET', '/pos/menu', { headers: staff })).body.data.permissions, ['menu', 'reports']);
  // Thêm lại email đang là nhân viên: giữ quyền đã chỉnh.
  await call('POST', '/pos/admin/staff', { body: { email }, headers: owner });
  assert.equal(await status('/pos/tables'), 403);
  // Quyền thực đơn không kéo theo quyền quản lý nhân viên.
  assert.equal(await status('/pos/admin/staff'), 403);

  // Sửa giá: nhật ký ghi người, trước và sau.
  const category = (await call('POST', '/pos/admin/categories', { body: { name: `Quyền ${tag}` }, headers: staff })).body.data;
  const product = (await call('POST', '/pos/admin/products',
    { body: { category_id: Number(category.id), name: `Món ${tag}`, price: 30000 }, headers: staff })).body.data;
  await call('PATCH', `/pos/admin/products/${product.id}`, { body: { price: 32000 }, headers: staff });
  const log = (await call('GET', '/pos/admin/activity', { headers: owner })).body.data;
  const price = log.find((e) => e.kind === 'price' && e.message.includes(tag));
  assert.equal(price.actor, email);
  assert.deepEqual(price.changes, [{ label: 'Giá', before: '30.000 đ', after: '32.000 đ' }]);
  const rights = log.find((e) => e.message === `Đổi quyền của ${email}`);
  assert.equal(rights.changes[0].after, 'Xem doanh thu, Thực đơn, giá, giảm giá');

  // Thu quyền thì không còn dòng quyền nào.
  await call('DELETE', `/pos/admin/staff/${staffId}`, { headers: owner });
  assert.equal(await status('/pos/reports/day'), 403);
  const left = await db.query('SELECT 1 FROM pos_permissions WHERE user_id = $1', [staffId]);
  assert.equal(left.rowCount, 0);
});
