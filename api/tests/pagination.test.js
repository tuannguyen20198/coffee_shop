// Chia trang lịch sử đơn của khách (việc 10): ?page=&per_page=, chạy cùng lọc theo trạng thái.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { parseOrderListQuery } = require('../src/routes/listQuery');
const { pageMeta } = require('../src/services/orderLifecycleService');
const { startServer, dbSkip, closeDb, newCustomer, cart, auth } = require('./helpers');

after(closeDb);

function rejected(query) {
  try {
    parseOrderListQuery(query);
  } catch (err) {
    assert.equal(err.status, 400);
    assert.equal(err.code, 'VALIDATION_FAILED');
    return { message: err.message, fields: err.details.fields };
  }
  assert.fail('phải bị từ chối');
}

test('parseOrderListQuery: mặc định trang 1, 20 đơn; nhận tới 100', () => {
  assert.deepEqual(parseOrderListQuery({}), { statuses: null, page: 1, perPage: 20 });
  assert.deepEqual(parseOrderListQuery({ page: '3', per_page: '100', status: 'placed' }), {
    statuses: ['placed'], page: 3, perPage: 100,
  });
  assert.equal(parseOrderListQuery({ per_page: '1' }).perPage, 1);
});

test('parseOrderListQuery: xin quá 100 đơn hay số trang sai → câu tiếng Việt', () => {
  const tooMany = rejected({ per_page: '101' });
  assert.equal(tooMany.message, 'Mỗi trang tối đa 100 đơn, bạn đang xin 101.');
  assert.deepEqual(tooMany.fields, { per_page: 'Mỗi trang tối đa 100 đơn, bạn đang xin 101.' });

  for (const v of ['0', '-1', '2.5', 'abc', '', '1e2']) {
    assert.match(rejected({ per_page: v }).fields.per_page, /từ 1 đến 100/, v);
    assert.match(rejected({ page: v }).fields.page, /Số trang là số nguyên/, v);
  }
  assert.ok(rejected({ page: '100001' }).fields.page, 'số trang vô lý');
  assert.match(rejected({ page: ['1', '2'] }).fields.page, /một lần/);

  const both = rejected({ page: '0', per_page: '500' });
  assert.equal(both.message, 'Số trang hoặc số đơn mỗi trang chưa đúng.');
  // Có ô lọc sai thì giữ câu báo của phần lọc, vẫn ghi đủ mọi ô sai.
  const mixed = rejected({ status: 'done', per_page: '500' });
  assert.equal(mixed.message, 'Cách lọc hoặc sắp xếp chưa đúng.');
  assert.deepEqual(Object.keys(mixed.fields).sort(), ['per_page', 'status']);
});

test('pageMeta: còn trang nữa không', () => {
  assert.deepEqual(pageMeta(1, 20, 0), { page: 1, per_page: 20, total: 0, has_next: false });
  assert.deepEqual(pageMeta(1, 2, 5), { page: 1, per_page: 2, total: 5, has_next: true });
  assert.equal(pageMeta(2, 2, 4).has_next, false, 'vừa hết ở trang 2');
  assert.equal(pageMeta(3, 2, 5).has_next, false);
  assert.equal(pageMeta(9, 2, 5).has_next, false, 'trang quá cuối');
});

test('GET /orders chia trang, cùng lọc trạng thái, tổng đếm sau khi lọc', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const headers = auth(await newCustomer());
  const codes = [];
  for (let i = 0; i < 5; i++) {
    const res = await call('POST', '/orders', { body: cart(), headers });
    assert.equal(res.status, 201, JSON.stringify(res.body));
    codes.push(res.body.data.order_code);
  }
  for (const code of [codes[0], codes[3]]) {
    assert.equal((await call('POST', `/orders/${code}/cancel`, { headers })).status, 200);
  }
  const newest = [...codes].reverse(); // mới nhất trước
  const get = (q) => call('GET', `/orders?${q}`, { headers });

  const all = await get('');
  assert.equal(all.status, 200);
  assert.deepEqual(all.body.meta, { page: 1, per_page: 20, total: 5, has_next: false });
  assert.deepEqual(all.body.data.map((o) => o.order_code), newest);

  // 5 đơn, 2 đơn mỗi trang: 2 + 2 + 1, không trùng, không sót.
  const seen = [];
  for (const [page, hasNext] of [[1, true], [2, true], [3, false]]) {
    const res = await get(`page=${page}&per_page=2`);
    assert.deepEqual(res.body.meta, { page, per_page: 2, total: 5, has_next: hasNext });
    seen.push(...res.body.data.map((o) => o.order_code));
  }
  assert.deepEqual(seen, newest);

  const past = await get('page=4&per_page=2');
  assert.equal(past.status, 200);
  assert.deepEqual(past.body, { data: [], meta: { page: 4, per_page: 2, total: 5, has_next: false } });

  // Lọc: 3 đơn còn "placed", tổng đếm sau khi lọc.
  const placedPlaced = newest.filter((c) => c !== codes[0] && c !== codes[3]);
  const p1 = await get('status=placed&per_page=2');
  assert.deepEqual(p1.body.meta, { page: 1, per_page: 2, total: 3, has_next: true });
  assert.deepEqual(p1.body.data.map((o) => o.order_code), placedPlaced.slice(0, 2));
  const p2 = await get('status=placed&per_page=2&page=2&sort=-created_at');
  assert.deepEqual(p2.body.meta, { page: 2, per_page: 2, total: 3, has_next: false });
  assert.deepEqual(p2.body.data.map((o) => o.order_code), placedPlaced.slice(2));
  assert.equal((await get('status=cancelled')).body.meta.total, 2);

  const tooMany = await get('per_page=500');
  assert.equal(tooMany.status, 400);
  assert.deepEqual(tooMany.body.error, {
    code: 'VALIDATION_FAILED',
    message: 'Mỗi trang tối đa 100 đơn, bạn đang xin 500.',
    details: { fields: { per_page: 'Mỗi trang tối đa 100 đơn, bạn đang xin 500.' } },
  });
});
