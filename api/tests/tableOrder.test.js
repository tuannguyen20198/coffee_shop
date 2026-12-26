// Khách quét mã ở bàn gọi món; nhân viên nhận thì món mới vào đơn bàn và xuống bếp.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const { startServer, dbSkip, closeDb, auth, newCustomer, exclusiveSales } = require('./helpers');

after(closeDb);

test('gọi món theo bàn: chờ nhận, nhận một lần, từ chối, đổi mã, trang in', { skip: dbSkip }, async (t) => {
  await exclusiveSales(t);
  const call = await startServer(t);
  const owner = auth(await newCustomer());
  await call('POST', '/shops', { body: { shop_name: `Bàn ${randomUUID().slice(0, 8)}`, owner_name: 'A', phone: '0901234567', address: 'x' }, headers: owner });
  const get = async (path) => (await call('GET', path, { headers: owner })).body.data;
  const post = (path, body) => call('POST', path, { body, headers: owner });

  const qr = await get('/pos/admin/table-qr');
  assert.equal(qr.tables.length, 5);
  const [first] = qr.tables;
  const link = new URL(first.link);
  const token = link.searchParams.get('ban');
  const slug = link.pathname.split('/')[2];
  const shop = { 'x-shop': slug };
  const guest = (method, path, body) => call(method, path, { body, headers: shop });

  assert.equal((await guest('GET', `/shop/table/${token}`)).body.data.name, 'Bàn 1');
  assert.equal((await guest('GET', '/shop/table/khong-co')).body.error.code, 'TABLE_NOT_FOUND');
  const rice = (await guest('GET', '/shop/menu')).body.data.products.find((p) => p.name === 'Cơm sườn');
  const body = { request_id: randomUUID(), items: [{ product_id: Number(rice.id), quantity: 2 }] };
  const sent = await guest('POST', `/shop/table/${token}/orders`, body);
  assert.equal(sent.status, 201);
  assert.equal(sent.body.data.total, 70000);
  assert.equal((await guest('POST', `/shop/table/${token}/orders`, body)).status, 200); // bấm lại

  // Chưa nhận thì bàn vẫn trống.
  assert.equal((await get('/pos/tables'))[0].order, null);
  const [ask] = await get('/pos/table-requests');
  assert.equal(ask.table_name, 'Bàn 1');
  assert.deepEqual(ask.summary, [{ name: 'Cơm sườn', quantity: 2, toppings: [], note: null }]);

  assert.equal((await post(`/pos/table-requests/${ask.id}/accept`)).status, 200);
  assert.equal((await post(`/pos/table-requests/${ask.id}/accept`)).status, 200);
  assert.equal((await get('/pos/tables'))[0].order.total, 70000);
  assert.equal((await post(`/pos/table-requests/${ask.id}/reject`)).status, 409);

  // Từ chối thì không vào đơn. Quá năm yêu cầu chờ thì dừng.
  const again = () => guest('POST', `/shop/table/${token}/orders`, { ...body, request_id: randomUUID() });
  for (let i = 0; i < 5; i += 1) assert.equal((await again()).status, 201);
  assert.equal((await again()).body.error.code, 'TOO_MANY_PENDING');
  const waiting = await get('/pos/table-requests');
  await post(`/pos/table-requests/${waiting[0].id}/reject`);
  assert.equal((await get('/pos/table-requests')).length, 4);
  assert.equal((await get('/pos/tables'))[0].order.total, 70000);

  // Trang in chỉ mở được bằng đường dẫn có vé.
  const origin = new URL(qr.print_url).origin;
  const page = await (await fetch(qr.print_url)).text();
  assert.equal(page.match(/<figure>/g).length, 5);
  assert.equal((await fetch(`${origin}/print/tables?k=sai`)).status, 403);
  assert.equal((await fetch(`${origin}/print/tables?k=${owner.authorization.slice(7)}`)).status, 403);

  // Đổi mã: mã cũ hết dùng.
  await post(`/pos/admin/tables/${first.id}/qr-reset`);
  assert.equal((await guest('GET', `/shop/table/${token}`)).status, 404);
});
