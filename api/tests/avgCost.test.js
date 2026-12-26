// Giá vốn bình quân và hao hụt trong lợi nhuận.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);

test('giá vốn theo giá bình quân, hàng hỏng trừ vào lãi, đơn cũ không đổi', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const tag = randomUUID().slice(0, 8);
  const post = (path, body) => call('POST', path, { body, headers: owner });
  const get = async (path) => (await call('GET', path, { headers: owner })).body.data;

  const ingredient = (await post('/pos/admin/ingredients', { name: `Thịt ${tag}`, unit: 'kg' })).body.data;
  const ingredientId = Number(ingredient.id);
  const now = async () => (await get('/pos/admin/ingredients')).find((i) => i.id === ingredient.id);
  const move = (kind, quantity, unit_price) => post(`/pos/admin/ingredients/${ingredientId}/moves`, { kind, quantity, unit_price });
  const category = (await post('/pos/admin/categories', { name: `BQ ${tag}` })).body.data;
  const product = (await post('/pos/admin/products', { category_id: Number(category.id), name: `Sườn BQ ${tag}`, price: 40000 })).body.data;
  await call('PUT', '/pos/admin/recipes',
    { body: { product_id: Number(product.id), items: [{ ingredient_id: ingredientId, quantity: 1 }] }, headers: owner });

  await move('in', 10, 100000);
  await move('in', 10, 200000);
  assert.equal((await now()).avg_cost, 150000);
  assert.equal((await now()).unit_cost, 200000);

  const before = await get('/pos/reports/profit');
  const sold = await post('/pos/orders',
    { request_id: randomUUID(), items: [{ product_id: Number(product.id), quantity: 2 }], cash_received: 80000 });
  assert.equal(sold.status, 201, JSON.stringify(sold.body));
  await move('out', 1); // hỏng 1 kg
  await move('adjust', 16); // đếm thiếu 1 kg (còn 17 theo sổ)
  const report = await get('/pos/reports/profit');
  assert.equal(report.cogs - before.cogs, 300000);
  assert.equal(report.waste - before.waste, 300000);
  assert.equal(report.net_profit, report.gross_profit - report.operating_cost - report.waste);

  // Nhập thêm giá khác: giá bình quân đổi, giá vốn đơn đã bán giữ nguyên.
  const phiếu = (await post('/pos/admin/purchases',
    { request_id: randomUUID(), items: [{ ingredient_id: ingredientId, quantity: 16, unit_price: 250000 }], method: 'cash' })).body.data;
  assert.equal((await now()).avg_cost, 200000);
  assert.equal((await get('/pos/reports/profit')).cogs, report.cogs);
  // Hủy phiếu: giá bình quân quay về.
  await post(`/pos/admin/purchases/${phiếu.id}/cancel`, { reason: 'nhầm' });
  assert.equal((await now()).avg_cost, 150000);
  assert.equal((await now()).stock, 16);
});
