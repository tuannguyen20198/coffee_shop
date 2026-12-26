// Nhà cung cấp, nhập hàng, công nợ.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);

test('nhập hàng nợ một phần, trả từ ngăn kéo trừ vào ca, hủy phiếu thì trả lại kho', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers = owner) => call('POST', path, { body, headers });
  const get = async (path) => (await call('GET', path, { headers: owner })).body.data;

  if (await get('/pos/shift')) await post('/pos/shift/close', { counted_cash: 0 });
  await new Promise((r) => setTimeout(r, 20));
  await post('/pos/shift/open', { opening_cash: 500000 });

  const supplier = (await post('/pos/admin/suppliers', { name: `Lò thịt ${tag}`, phone: '0900000000' })).body.data;
  const supplierId = Number(supplier.id);
  const ingredient = (await post('/pos/admin/ingredients', { name: `Sườn ${tag}`, unit: 'kg' })).body.data;
  const stock = async () => (await get('/pos/admin/ingredients')).find((i) => i.id === ingredient.id);
  const body = (extra = {}) => ({
    request_id: randomUUID(), supplier_id: supplierId, items: [{ ingredient_id: Number(ingredient.id), quantity: 2.5, unit_price: 100000 }],
    ...extra,
  });

  assert.equal((await post('/pos/admin/purchases', body(), staff)).status, 403);
  assert.equal((await post('/pos/admin/purchases', body({ supplier_id: null, paid: 0 }))).status, 400);
  assert.equal((await post('/pos/admin/purchases', body({ paid: 300000, method: 'cash' }))).status, 400);

  const request = body({ paid: 100000, method: 'drawer' });
  const first = await post('/pos/admin/purchases', request);
  assert.equal(first.status, 201, JSON.stringify(first.body));
  assert.equal(first.body.data.total, 250000);
  assert.equal(first.body.data.paid, 100000);
  assert.equal((await post('/pos/admin/purchases', request)).status, 200); // bấm lại không nhập đôi
  assert.equal((await stock()).stock, 2.5);
  assert.equal((await stock()).unit_cost, 100000);

  const pay = (amount, method = 'drawer', request_id = randomUUID()) =>
    post(`/pos/admin/suppliers/${supplierId}/pay`, { request_id, amount, method });
  assert.equal((await pay(200000)).body.error.code, 'DEBT_CHANGED');
  const paid = await pay(50000);
  assert.equal(paid.body.data.balance, 100000);
  await pay(20000, 'vietqr'); // không động tới ngăn kéo
  assert.equal((await get('/pos/shift')).expected_cash, 350000);

  // Hủy phiếu nhập sai: kho trả lại, số trả kèm phiếu không còn tính.
  const wrong = (await post('/pos/admin/purchases', body({ paid: 40000, method: 'drawer' }))).body.data;
  assert.equal((await stock()).stock, 5);
  assert.equal((await get('/pos/shift')).expected_cash, 310000);
  const cancelled = await post(`/pos/admin/purchases/${wrong.id}/cancel`, { reason: 'nhập nhầm' });
  assert.ok(cancelled.body.data.cancelled_at);
  await post(`/pos/admin/purchases/${wrong.id}/cancel`, { reason: 'bấm lại' });
  assert.equal((await stock()).stock, 2.5);
  assert.equal((await get('/pos/shift')).expected_cash, 350000);
  assert.equal((await get(`/pos/admin/suppliers/${supplierId}`)).balance, 80000);

  const closed = (await post('/pos/shift/close', { counted_cash: 350000 })).body.data;
  assert.equal(closed.supplier_cash, 150000);
  assert.equal(closed.difference, 0);

  const log = await get('/pos/admin/activity');
  assert.ok(log.some((e) => e.message === `Thêm nhà cung cấp Lò thịt ${tag}`));
  assert.ok(log.some((e) => e.message.startsWith('Hủy phiếu nhập')));
});
