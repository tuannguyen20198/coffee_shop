// Lọc và sắp xếp: thực đơn (việc 7) và lịch sử đơn của khách (việc 10).
// Phần kiểm tham số và sắp xếp là hàm thuần, chạy không cần database.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { parseMenuQuery, parseOrderListQuery } = require('../src/routes/listQuery');
const { filterAndSortProducts } = require('../src/services/menuService');
const { startServer, dbSkip, closeDb, newCustomer, cart, auth } = require('./helpers');

after(closeDb);

// Bắt lỗi 400 và trả về details.fields để so.
function fieldsOf(fn) {
  try {
    fn();
  } catch (err) {
    assert.equal(err.status, 400);
    assert.equal(err.code, 'VALIDATION_FAILED');
    assert.equal(err.message, 'Cách lọc hoặc sắp xếp chưa đúng.');
    return err.details.fields;
  }
  assert.fail('phải bị từ chối');
}

test('parseMenuQuery nhận đúng category_id, q, sort', () => {
  assert.deepEqual(parseMenuQuery({}), { categoryId: null, search: null, sort: null });
  assert.deepEqual(parseMenuQuery({ category_id: '2', q: '  trà ', sort: 'price' }), {
    categoryId: 2, search: 'trà', sort: 'price',
  });
  for (const sort of ['-price', 'name', '-name']) assert.equal(parseMenuQuery({ sort }).sort, sort);
  assert.equal(parseMenuQuery({ q: '   ' }).search, null, 'để trống = không tìm');
});

test('parseMenuQuery từ chối cột lạ, giá trị lạ, ô lạ, ô gửi hai lần', () => {
  const sortFields = fieldsOf(() => parseMenuQuery({ sort: 'created_at' }));
  assert.match(sortFields.sort, /Không sắp xếp được theo "created_at"/);
  assert.ok(Object.keys(fieldsOf(() => parseMenuQuery({ sort: 'price; DROP TABLE products' }))).includes('sort'));
  assert.ok(fieldsOf(() => parseMenuQuery({ sort: 'PRICE' })).sort);
  for (const id of ['tra', '0', '-1', '2.5', '', '1e3']) {
    assert.match(fieldsOf(() => parseMenuQuery({ category_id: id })).category_id, /số nguyên dương/, id);
  }
  assert.match(fieldsOf(() => parseMenuQuery({ q: 'a'.repeat(51) })).q, /tối đa 50/);
  assert.match(fieldsOf(() => parseMenuQuery({ order: 'desc' })).order, /Không lọc hay sắp xếp được theo "order"/);
  assert.match(fieldsOf(() => parseMenuQuery({ sort: ['price', 'name'] })).sort, /một lần/);
  // Nhiều ô sai thì báo đủ cả.
  assert.deepEqual(Object.keys(fieldsOf(() => parseMenuQuery({ sort: 'x', category_id: 'y' }))).sort(), ['category_id', 'sort']);
});

test('parseOrderListQuery: lọc theo trạng thái, chỉ xếp mới nhất trước', () => {
  const firstPage = { page: 1, perPage: 20 };
  assert.deepEqual(parseOrderListQuery({}), { statuses: null, ...firstPage });
  assert.deepEqual(parseOrderListQuery({ status: 'placed' }), { statuses: ['placed'], ...firstPage });
  assert.deepEqual(parseOrderListQuery({ status: 'placed,preparing,placed', sort: '-created_at' }), {
    statuses: ['placed', 'preparing'], ...firstPage,
  });
  assert.match(fieldsOf(() => parseOrderListQuery({ status: 'done' })).status, /Không có trạng thái "done"/);
  assert.ok(fieldsOf(() => parseOrderListQuery({ status: '' })).status);
  assert.match(fieldsOf(() => parseOrderListQuery({ sort: 'total' })).sort, /mới nhất trước/);
  assert.ok(fieldsOf(() => parseOrderListQuery({ sort: 'created_at' })).sort, 'chỉ nhận mới nhất trước');
  assert.ok(fieldsOf(() => parseOrderListQuery({ user_id: '1' })).user_id);
});

const rows = [
  { id: 1, category_id: 1, name: 'Cà phê sữa đá', base_price: 29000 },
  { id: 2, category_id: 1, name: 'Bạc xỉu', base_price: 32000 },
  { id: 3, category_id: 1, name: 'Cà phê đen đá', base_price: 25000 },
  { id: 6, category_id: 2, name: 'Trà đào cam sả', base_price: 35000 },
  { id: 10, category_id: 2, name: 'Trà tắc mật ong', base_price: 29000 },
  { id: 9, category_id: 2, name: 'Trà ô long sữa', base_price: 37000 },
];
const ids = (list) => list.map((p) => p.id);

test('filterAndSortProducts: tìm không phân biệt hoa thường, có dấu hay không', () => {
  assert.deepEqual(ids(filterAndSortProducts(rows, { search: 'trà' })), [6, 10, 9]);
  assert.deepEqual(ids(filterAndSortProducts(rows, { search: 'TRA' })), [6, 10, 9]);
  assert.deepEqual(ids(filterAndSortProducts(rows, { search: 'den da' })), [3]);
  assert.deepEqual(ids(filterAndSortProducts(rows, { search: 'không có' })), []);
});

test('filterAndSortProducts: sắp xếp trong từng nhóm, nhóm giữ thứ tự của quán', () => {
  assert.deepEqual(ids(filterAndSortProducts(rows)), [1, 2, 3, 6, 10, 9], 'không sort = thứ tự của quán');
  assert.deepEqual(ids(filterAndSortProducts(rows, { sort: 'price' })), [3, 1, 2, 10, 6, 9]);
  assert.deepEqual(ids(filterAndSortProducts(rows, { sort: '-price' })), [2, 1, 3, 9, 6, 10]);
  // Theo bảng chữ tiếng Việt: "Bạc" trước "Cà"; "đen" trước "sữa"; "đào" < "ô long" < "tắc".
  assert.deepEqual(ids(filterAndSortProducts(rows, { sort: 'name' })), [2, 3, 1, 6, 9, 10]);
  assert.deepEqual(ids(filterAndSortProducts(rows, { sort: '-name' })), [1, 3, 2, 10, 9, 6]);
});

test('GET /menu?category_id=2&sort=price: chỉ món trà, rẻ trước', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const all = await call('GET', '/menu');
  const tea = all.body.data.categories.find((c) => c.name === 'Trà');
  const res = await call('GET', `/menu?category_id=${tea.id}&sort=price`);
  assert.equal(res.status, 200, JSON.stringify(res.body));
  assert.deepEqual(res.body.data.categories.map((c) => c.name), ['Trà']);
  const prices = res.body.data.categories[0].products.map((p) => p.price);
  assert.deepEqual(prices, [...prices].sort((a, b) => a - b));
  assert.ok(!res.body.data.categories[0].products.some((p) => p.name === 'Trà vải'), 'món ẩn vẫn ẩn');
});

test('GET /menu?q=tra: tìm theo tên không dấu', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const res = await call('GET', '/menu?q=tra&sort=-name');
  assert.equal(res.status, 200);
  const names = res.body.data.categories.flatMap((c) => c.products.map((p) => p.name));
  assert.ok(names.length > 0);
  assert.ok(names.every((n) => /tr[aà]/i.test(n)), names.join(' | '));
});

test('GET /menu: cột lạ, nhóm không có → báo lỗi tiếng Việt', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const bad = await call('GET', '/menu?category_id=2&sort=cost');
  assert.equal(bad.status, 400);
  assert.equal(bad.body.error.code, 'VALIDATION_FAILED');
  assert.equal(bad.body.error.message, 'Cách lọc hoặc sắp xếp chưa đúng.');
  assert.match(bad.body.error.details.fields.sort, /Không sắp xếp được theo "cost"/);

  const missing = await call('GET', '/menu?category_id=999999');
  assert.equal(missing.status, 404);
  assert.deepEqual(missing.body.error, {
    code: 'CATEGORY_NOT_FOUND', message: 'Không có nhóm món này.', details: { category_id: 999999 },
  });
});

test('GET /orders?status=: chỉ đơn đúng trạng thái, mới nhất trước', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const userId = await newCustomer();
  const headers = auth(userId);
  const codes = [];
  for (let i = 0; i < 3; i++) {
    const res = await call('POST', '/orders', { body: cart(), headers });
    assert.equal(res.status, 201, JSON.stringify(res.body));
    codes.push(res.body.data.order_code);
  }
  assert.equal((await call('POST', `/orders/${codes[1]}/cancel`, { headers })).status, 200);

  const placed = await call('GET', '/orders?status=placed&sort=-created_at', { headers });
  assert.equal(placed.status, 200);
  assert.deepEqual(placed.body.data.map((o) => o.order_code), [codes[2], codes[0]]);

  const cancelled = await call('GET', '/orders?status=cancelled', { headers });
  assert.deepEqual(cancelled.body.data.map((o) => o.order_code), [codes[1]]);

  const both = await call('GET', '/orders?status=placed,cancelled', { headers });
  assert.deepEqual(both.body.data.map((o) => o.order_code), [codes[2], codes[1], codes[0]]);

  const bad = await call('GET', '/orders?sort=total', { headers });
  assert.equal(bad.status, 400);
  assert.match(bad.body.error.details.fields.sort, /mới nhất trước/);
});
