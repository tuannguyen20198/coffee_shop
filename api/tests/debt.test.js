// Sổ nợ: bán nợ tính doanh thu ngay, tiền chỉ vào ca khi khách trả.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID, randomInt } = require('node:crypto');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);

test('bán nợ → thu một phần → hủy đơn; ca chỉ tính tiền đã thu', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body, headers = staff) => call('POST', path, { body, headers });
  const get = async (path, headers = owner) => (await call('GET', path, { headers })).body.data;
  const category = (await post('/pos/admin/categories', { name: `Nợ ${tag}` }, owner)).body.data;
  const product = (await post('/pos/admin/products', { category_id: Number(category.id), name: `Cơm nợ ${tag}`, price: 30000 }, owner)).body.data;
  const items = [{ product_id: Number(product.id), quantity: 2 }];
  const phone = `09${String(randomInt(0, 1e8)).padStart(8, '0')}`;
  const sell = (extra) => post('/pos/orders', { request_id: randomUUID(), items, payment_method: 'debt', ...extra });

  assert.equal((await sell({})).status, 400); // thiếu tên, số điện thoại
  if (!(await get('/pos/shift'))) await post('/pos/shift/open', { opening_cash: 100000 });
  const cashInShift = async () => (await get('/pos/shift')).cash_sales;
  const report = async () => get('/pos/reports/day');
  const [shiftBefore, before] = [await cashInShift(), await report()];

  const sold = await sell({ customer_name: 'Chú Ba', phone });
  assert.equal(sold.status, 201, JSON.stringify(sold.body));
  assert.equal(sold.body.data.payment_method, 'debt');
  const afterSale = await report();
  assert.equal(afterSale.revenue - before.revenue, 60000);
  assert.equal(afterSale.debt_revenue - before.debt_revenue, 60000);
  assert.equal(afterSale.cash_revenue, before.cash_revenue);
  assert.equal(await cashInShift(), shiftBefore);

  // Đơn của bàn cũng ghi nợ được, cộng dồn theo số điện thoại.
  const table = (await post('/pos/admin/tables', { name: `N-${tag}` }, owner)).body.data;
  await post(`/pos/tables/${table.id}/items`, { request_id: randomUUID(), items });
  const onTable = await post(`/pos/tables/${table.id}/pay`,
    { payment_method: 'debt', expected_total: 60000, customer_name: 'Chú Ba', phone });
  assert.equal(onTable.status, 200, JSON.stringify(onTable.body));
  const balance = async () => (await get(`/pos/debts/${phone}`, staff)).balance;
  assert.equal(await balance(), 120000);
  assert.equal((await get('/pos/debts', staff)).find((d) => d.phone === phone).name, 'Chú Ba');

  const pay = (amount, request_id = randomUUID()) => post(`/pos/debts/${phone}/pay`, { request_id, amount, method: 'cash' });
  assert.equal((await pay(130000)).body.error.code, 'DEBT_CHANGED');
  assert.equal((await pay(0)).status, 400);
  const once = randomUUID();
  assert.equal((await pay(50000, once)).body.data.balance, 70000);
  assert.equal((await pay(50000, once)).body.data.balance, 70000); // không thu hai lần
  assert.equal(await cashInShift() - shiftBefore, 50000);
  assert.equal((await report()).revenue - before.revenue, 120000); // thu nợ không phải doanh thu mới

  await post(`/pos/orders/${sold.body.data.order_code}/cancel`, { reason: 'ghi nhầm' }, owner);
  assert.equal(await balance(), 10000);
  assert.equal((await call('GET', '/pos/debts', {})).status, 401);
});
