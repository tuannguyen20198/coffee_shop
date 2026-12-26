// Hai quán gọi chéo nhau: chủ quán B không xem, không sửa được gì của quán A qua bất kỳ route nào.
// Mỗi lời gọi sau đó được chạy lại bằng chủ quán A để chắc rằng nó đúng khuôn — bị từ chối là vì khác quán,
// không phải vì gửi sai dữ liệu. Route mới của quầy chưa có trong bảng ATTACKS thì test đỏ.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const db = require('../src/repositories/db');
const { startServer, dbSkip, closeDb, auth, newCustomer } = require('./helpers');

after(closeDb);

const ROUTE_FILES = ['posRoutes', 'stockRoutes', 'settingsRoutes', 'onlineRoutes', 'tableRoutes', 'shiftRoutes',
  'activityRoutes', 'debtRoutes', 'shopRoutes', 'supportRoutes', 'tableOrderRoutes', 'customerRoutes', 'supplierRoutes', 'attendanceRoutes', 'zoneRoutes', 'kitchenRoutes'];
const allRoutes = () => ROUTE_FILES.flatMap((file) => require(`../src/routes/${file}`).stack
  .filter((layer) => layer.route)
  .flatMap((layer) => Object.keys(layer.route.methods).map((m) => `${m.toUpperCase()} ${layer.route.path}`)));

async function newShop(role = 'owner') {
  const slug = `quan-${randomUUID().slice(0, 8)}`;
  const id = (await db.query('INSERT INTO shops (name, slug) VALUES ($1, $1) RETURNING id', [slug])).rows[0].id;
  const userId = await newCustomer(); // chưa thuộc quán nào
  await db.query('INSERT INTO shop_members (shop_id, user_id, role) VALUES ($1, $2, $3)', [id, userId, role]);
  return { id, slug, userId, headers: { ...auth(userId), 'x-shop': slug } };
}

// Toàn bộ dữ liệu của một quán, để so trước và sau.
async function snapshot(shopId) {
  const { rows: tables } = await db.query(
    "SELECT table_name AS t FROM information_schema.columns WHERE table_schema = 'public' AND column_name = 'shop_id' ORDER BY 1");
  const out = {};
  for (const { t } of tables) {
    out[t] = (await db.query(`SELECT to_jsonb(x)::text AS row FROM ${t} x WHERE shop_id = $1 ORDER BY 1`, [shopId])).rows.map((r) => r.row);
  }
  out.shops = [JSON.stringify((await db.query('SELECT * FROM shops WHERE id = $1', [shopId])).rows)];
  return out;
}

// Dựng quán A có đủ mọi thứ, mang dấu `tag` để nhận ra nếu lọt sang quán khác.
async function fill(call, shop) {
  const tag = `bimat${randomUUID().slice(0, 8)}`;
  const phone = `09${String(Date.now()).slice(-8)}`;
  const must = async (method, path, body) => {
    const res = await call(method, path, { body, headers: shop.headers });
    assert.ok(res.status < 300, `${method} ${path}: ${res.status} ${JSON.stringify(res.body)}`);
    return res.body.data;
  };
  const one = async (sql) => (await db.query(sql, [shop.id])).rows[0].id;

  await must('PUT', '/pos/admin/settings', { open_time: '00:00', close_time: '23:59', online_mode: 'open', qr_image_url: `https://x.test/${tag}.png`, loyalty_enabled: true });
  const category = (await must('POST', '/pos/admin/categories', { name: `Nhóm ${tag}` })).id;
  const product = (await must('POST', '/pos/admin/products', { category_id: category, name: `Cơm ${tag}`, price: 40000 })).id;
  const topping = (await must('POST', '/pos/admin/toppings', { name: `Trứng ${tag}`, price: 5000 })).id;
  const ingredient = (await must('POST', '/pos/admin/ingredients', { name: `Gạo ${tag}`, unit: 'kg' })).id;
  await must('POST', `/pos/admin/ingredients/${ingredient}/moves`, { kind: 'in', quantity: 100, unit_price: 20000, note: tag });
  await must('PUT', '/pos/admin/recipes', { product_id: product, items: [{ ingredient_id: ingredient, quantity: 0.2 }] });
  const discount = (await must('POST', '/pos/admin/discounts', { code: `A${tag.slice(5)}`, discount_type: 'amount', discount_value: 1000, starts_on: '2020-01-01', ends_on: '2099-01-01' })).id;
  const table = (await must('POST', '/pos/admin/tables', { name: `Bàn ${tag}`.slice(0, 30) })).id;
  const table2 = (await must('POST', '/pos/admin/tables', { name: `Hai ${tag}`.slice(0, 30) })).id;
  const zone = (await must('POST', '/pos/admin/zones', { name: `Khu ${tag}`, fee: 10000 })).id;
  const supplier = (await must('POST', '/pos/admin/suppliers', { name: `Chợ ${tag}` })).id;
  await must('POST', '/pos/admin/purchases', { request_id: randomUUID(), supplier_id: supplier, items: [{ ingredient_id: ingredient, quantity: 1, unit_price: 20000 }], paid: 0, note: tag });
  const purchase = await one('SELECT id FROM pos_purchases WHERE shop_id = $1');
  await must('POST', '/pos/shift/open', { opening_cash: 0 });
  await must('POST', '/pos/shift/close', { counted_cash: 0 });
  const shift = await one('SELECT id FROM pos_shifts WHERE shop_id = $1');
  await must('POST', '/pos/shift/open', { opening_cash: 0 });
  await must('POST', '/pos/attendance/in');
  const entry = await one('SELECT id FROM pos_attendance WHERE shop_id = $1');
  const staffEmail = `${tag}@example.com`;
  const staff = (await must('POST', '/pos/admin/staff', { email: staffEmail })).id;

  const items = [{ product_id: product, quantity: 1 }];
  const sale = await must('POST', '/pos/orders', { request_id: randomUUID(), items, cash_received: 40000, note: tag });
  await must('POST', '/pos/orders', { request_id: randomUUID(), items, payment_method: 'debt', customer_name: `Anh ${tag}`, phone });
  await must('POST', `/pos/tables/${table}/items`, { request_id: randomUUID(), items: [{ product_id: product, quantity: 3 }] });
  const line = await one("SELECT i.id FROM pos_order_items i JOIN pos_orders o ON o.id = i.order_id WHERE o.shop_id = $1 AND o.status = 'pending'");
  const tableCode = (await db.query("SELECT order_code FROM pos_orders WHERE shop_id = $1 AND status = 'pending'", [shop.id])).rows[0].order_code;
  const token = (await db.query('SELECT qr_token FROM pos_tables WHERE id = $1', [table])).rows[0].qr_token;
  await must('POST', `/shop/table/${token}/orders`, { request_id: randomUUID(), items });
  const ask = await one('SELECT id FROM pos_table_requests WHERE shop_id = $1');
  const online = await must('POST', '/shop/orders', { request_id: randomUUID(), items, customer_name: `Web ${tag}`, phone, pickup_time: '23:58' });

  return { tag, phone, category, product, topping, ingredient, discount, table, table2, zone, supplier, purchase, shift, entry, staff, staffEmail, token, ask,
    sale: sale.order_code, online: online.order_code, tableCode, line, items };
}

// [route, đường dẫn thật, thân, B phải bị từ chối?]. Thứ tự là thứ tự chạy lại bằng chủ quán A.
const ATTACKS = (a) => [
  ['GET /pos/menu', '/pos/menu'],
  ['GET /pos/orders', '/pos/orders'],
  ['GET /pos/orders/search', `/pos/orders/search?q=${a.phone}`],
  ['GET /pos/reports/day', '/pos/reports/day'],
  ['GET /pos/reports/profit', '/pos/reports/profit'],
  ['GET /pos/kitchen', '/pos/kitchen'],
  ['GET /pos/tables', '/pos/tables'],
  ['GET /pos/shift', '/pos/shift'],
  ['GET /pos/admin/shifts', '/pos/admin/shifts'],
  ['GET /pos/debts', '/pos/debts'],
  ['GET /pos/online-orders', '/pos/online-orders'],
  ['GET /pos/attendance', '/pos/attendance'],
  ['GET /pos/admin/attendance', '/pos/admin/attendance'],
  ['GET /pos/admin/activity', '/pos/admin/activity'],
  ['GET /pos/admin/customers', '/pos/admin/customers'],
  ['GET /pos/admin/discounts', '/pos/admin/discounts'],
  ['GET /pos/admin/ingredients', '/pos/admin/ingredients'],
  ['GET /pos/admin/recipes', '/pos/admin/recipes'],
  ['GET /pos/admin/suppliers', '/pos/admin/suppliers'],
  ['GET /pos/admin/purchases', '/pos/admin/purchases'],
  ['GET /pos/admin/zones', '/pos/admin/zones'],
  ['GET /pos/admin/settings', '/pos/admin/settings'],
  ['GET /pos/admin/staff', '/pos/admin/staff'],
  ['GET /pos/admin/permissions', '/pos/admin/permissions'],
  ['GET /shop/menu', '/shop/menu'],
  ['GET /shop/info', '/shop/info'],
  ['GET /announcements', '/announcements'],
  ['GET /shop/table/:token', `/shop/table/${a.token}`, undefined, true],
  ['POST /shop/table/:token/orders', `/shop/table/${a.token}/orders`, { request_id: randomUUID(), items: a.items }, true],
  ['GET /pos/table-requests', '/pos/table-requests'],
  ['GET /pos/admin/table-qr', '/pos/admin/table-qr', undefined, false, 'onlyA'],
  ['GET /support', '/support'],
  ['POST /support', '/support', { message: `Hỏi ${a.tag}` }, false, 'onlyA'],
  ['GET /pos/admin/subscription', '/pos/admin/subscription'],
  ['GET /pos/admin/shop', '/pos/admin/shop'],
  ['PUT /pos/admin/shop', '/pos/admin/shop', { name: `Đổi ${a.tag}` }, false, 'onlyA'],
  ['POST /shops', '/shops', { shop_name: 'Thêm', owner_name: 'X', phone: '0900000000', address: 'x' }, true, 'conflict'],
  ['POST /pos/loyalty', '/pos/loyalty', { phone: a.phone }],

  // Đụng thẳng vào mã số của quán A.
  ['GET /pos/debts/:phone', `/pos/debts/${a.phone}`, undefined, true],
  ['POST /pos/debts/:phone/pay', `/pos/debts/${a.phone}/pay`, { request_id: randomUUID(), amount: 1000, method: 'cash' }, true],
  ['PUT /pos/admin/customers/:phone', `/pos/admin/customers/${a.phone}`, { note: 'x' }, true],
  ['GET /pos/admin/suppliers/:id', `/pos/admin/suppliers/${a.supplier}`, undefined, true],
  ['PATCH /pos/admin/suppliers/:id', `/pos/admin/suppliers/${a.supplier}`, { note: 'x' }, true],
  ['POST /pos/admin/suppliers/:id/pay', `/pos/admin/suppliers/${a.supplier}/pay`, { request_id: randomUUID(), amount: 1000, method: 'cash' }, true],
  ['POST /pos/admin/suppliers', '/pos/admin/suppliers', { name: `Vựa ${a.tag}` }, false, 'onlyA'],
  ['POST /pos/admin/expenses', '/pos/admin/expenses', { category: 'other', amount: 1000, spent_on: '2026-01-01' }, false, 'onlyA'],
  ['POST /pos/admin/purchases', '/pos/admin/purchases', { request_id: randomUUID(), supplier_id: a.supplier, items: [{ ingredient_id: a.ingredient, quantity: 1, unit_price: 1000 }], paid: 0 }, true],
  ['POST /pos/admin/purchases/:id/cancel', `/pos/admin/purchases/${a.purchase}/cancel`, { reason: 'x' }, true],
  ['POST /pos/admin/ingredients', '/pos/admin/ingredients', { name: `Gạo ${a.tag}-moi`, unit: 'kg' }, false, 'onlyA'],
  ['POST /pos/admin/ingredients/:id/moves', `/pos/admin/ingredients/${a.ingredient}/moves`, { kind: 'in', quantity: 1 }, true],
  ['GET /pos/admin/ingredients/:id/moves', `/pos/admin/ingredients/${a.ingredient}/moves`],
  ['PUT /pos/admin/recipes', '/pos/admin/recipes', { product_id: a.product, items: [{ ingredient_id: a.ingredient, quantity: 0.3 }] }, true],
  ['POST /pos/admin/categories', '/pos/admin/categories', { name: `Mới ${a.tag}` }, false, 'onlyA'],
  ['PATCH /pos/admin/categories/:id', `/pos/admin/categories/${a.category}`, { name: `Đổi ${a.tag}` }, true],
  ['DELETE /pos/admin/categories/:id', `/pos/admin/categories/${a.category}`, undefined, true, 'conflict'],
  ['PUT /pos/admin/categories/order', '/pos/admin/categories/order', { ids: [a.category] }],
  ['POST /pos/admin/products', '/pos/admin/products', { category_id: a.category, name: `Món ${a.tag}`, price: 1000 }, true],
  ['PATCH /pos/admin/products/:id', `/pos/admin/products/${a.product}`, { price: 41000 }, true],
  ['PUT /pos/admin/products/order', '/pos/admin/products/order', { ids: [a.product] }],
  ['POST /pos/products/:id/sold-out', `/pos/products/${a.product}/sold-out`, { sold_out: false }, true],
  ['POST /pos/admin/toppings', '/pos/admin/toppings', { name: `Chả ${a.tag}`, price: 1000 }, false, 'onlyA'],
  ['PATCH /pos/admin/toppings/:id', `/pos/admin/toppings/${a.topping}`, { price: 6000 }, true],
  ['POST /pos/admin/discounts', '/pos/admin/discounts', { code: `B${a.tag.slice(5)}`, discount_type: 'amount', discount_value: 1000, product_id: a.product, starts_on: '2020-01-01', ends_on: '2099-01-01' }, true],
  ['PATCH /pos/admin/discounts/:id', `/pos/admin/discounts/${a.discount}`, { is_active: false }, true],
  ['PUT /pos/admin/settings', '/pos/admin/settings', { open_time: '00:00', close_time: '23:59', online_mode: 'open' }, false, 'onlyA'],
  ['POST /pos/admin/tables', '/pos/admin/tables', { name: `Ba ${a.tag}`.slice(0, 30) }, false, 'onlyA'],
  ['POST /pos/table-requests/:id/accept', `/pos/table-requests/${a.ask}/accept`, undefined, true],
  ['POST /pos/table-requests/:id/reject', `/pos/table-requests/${a.ask}/reject`, undefined, true, 'conflict'],
  ['POST /pos/admin/tables/:id/qr-reset', `/pos/admin/tables/${a.table2}/qr-reset`, undefined, true],
  ['PATCH /pos/admin/tables/:id', `/pos/admin/tables/${a.table2}`, { is_hidden: false }, true],
  ['POST /pos/admin/zones', '/pos/admin/zones', { name: `Xa ${a.tag}`, fee: 1 }, false, 'onlyA'],
  ['PATCH /pos/admin/zones/:id', `/pos/admin/zones/${a.zone}`, { fee: 11000 }, true],
  ['POST /pos/quote', '/pos/quote', { items: a.items }, true],
  ['POST /shop/quote', '/shop/quote', { items: a.items }, true],
  ['POST /pos/orders', '/pos/orders', { request_id: randomUUID(), items: a.items, cash_received: 100000 }, true],
  ['POST /shop/orders', '/shop/orders', { request_id: randomUUID(), items: a.items, customer_name: 'X', phone: a.phone, pickup_time: '23:58' }, true],
  ['POST /shop/orders/lookup', '/shop/orders/lookup', { order_code: a.online, phone: a.phone }, true],
  ['POST /pos/kitchen/:code/done', `/pos/kitchen/${a.tableCode}/done`, { item_ids: [a.line] }, true],
  ['PATCH /pos/tables/:id/items/:itemId', `/pos/tables/${a.table}/items/${a.line}`, { served: false }, true],
  ['POST /pos/tables/:id/items', `/pos/tables/${a.table}/items`, { request_id: randomUUID(), items: a.items }, true],
  ['POST /pos/tables/:id/quote', `/pos/tables/${a.table}/quote`, {}, true],
  ['DELETE /pos/tables/:id/items/:itemId', `/pos/tables/${a.table}/items/${a.line}`, undefined, true],
  ['POST /pos/tables/:id/move', `/pos/tables/${a.table}/move`, { to_table_id: a.table2 }, true],
  ['POST /pos/tables/:id/merge', `/pos/tables/${a.table2}/merge`, { to_table_id: a.table }, true, 'conflict'],
  ['POST /pos/tables/:id/pay', `/pos/tables/${a.table2}/pay`, { payment_method: 'cash', expected_total: 0, cash_received: 0 }, true, 'conflict'],
  ['POST /pos/online-orders/:code/advance', `/pos/online-orders/${a.online}/advance`, { progress: 'preparing' }, true, 'conflict'],
  ['POST /pos/online-orders/:code/collect', `/pos/online-orders/${a.online}/collect`, { payment_method: 'cash' }, true, 'conflict'],
  ['POST /pos/online-orders/:code/cancel', `/pos/online-orders/${a.online}/cancel`, { reason: 'x' }, true, 'conflict'],
  ['POST /pos/orders/:code/cancel', `/pos/orders/${a.sale}/cancel`, { reason: 'x' }, true],
  ['POST /pos/shift/close', '/pos/shift/close', { counted_cash: 0 }, false, 'onlyA'],
  ['POST /pos/shift/open', '/pos/shift/open', { opening_cash: 0 }, false, 'onlyA'],
  ['PUT /pos/admin/shifts/:id/transfer', `/pos/admin/shifts/${a.shift}/transfer`, { counted_transfer: 0 }, true, 'conflict'],
  ['POST /pos/attendance/in', '/pos/attendance/in', undefined, false, 'onlyA'],
  ['POST /pos/attendance/out', '/pos/attendance/out', undefined, false, 'onlyA'],
  ['PATCH /pos/admin/attendance/:id', `/pos/admin/attendance/${a.entry}`, { time_in: '01:00', time_out: '02:00' }, true, 'conflict'],
  ['POST /pos/admin/staff', '/pos/admin/staff', { email: a.staffEmail }, false, 'onlyA'],
  ['PUT /pos/admin/staff/:id/permissions', `/pos/admin/staff/${a.staff}/permissions`, { permissions: ['sell'] }, true],
  ['DELETE /pos/admin/staff/:id', `/pos/admin/staff/${a.staff}`, undefined, true],
];

test('hai quán: chủ quán này không xem, không sửa được gì của quán kia', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const shopA = await newShop();
  const shopB = await newShop();
  const a = await fill(call, shopA);
  const attacks = ATTACKS(a);

  await t.test('route nào của quầy cũng có trong bảng', () => {
    assert.deepEqual(allRoutes().filter((r) => !attacks.some(([name]) => name === r)), []);
    assert.deepEqual(attacks.map(([name]) => name).filter((r) => !allRoutes().includes(r)), []);
  });

  const before = await snapshot(shopA.id);

  await t.test('chủ quán B gọi vào dữ liệu quán A', async () => {
    const leaks = [];
    for (const [name, path, body, denied, mode] of attacks) {
      if (mode === 'onlyA' && name === 'POST /pos/admin/staff') continue; // B thêm cùng email là việc hợp lệ của quán B
      const res = await call(name.split(' ')[0], path, { body, headers: shopB.headers });
      const text = JSON.stringify(res.body).replaceAll(`q=${a.phone}`, '');
      // Lời gọi tạo mới của B được phép thành công (tạo trong quán B), nên câu trả lời có thể nhắc lại tên B vừa gửi.
      if (mode !== 'onlyA' && text.includes(a.tag)) leaks.push(`${name}: lộ dữ liệu ${text.slice(0, 200)}`);
      if (denied && res.status < 400) leaks.push(`${name}: ${res.status} đáng lẽ bị từ chối`);
      if (res.status >= 500) leaks.push(`${name}: ${res.status} lỗi máy chủ`);
    }
    assert.deepEqual(leaks, []);
    assert.deepEqual(await snapshot(shopA.id), before);
  });

  await t.test('nêu tên quán A trong X-Shop không làm B thành người của quán A', async () => {
    const forged = { ...shopB.headers, 'x-shop': shopA.slug };
    for (const path of ['/pos/menu', '/pos/orders', '/pos/admin/settings', '/pos/admin/staff', '/pos/tables']) {
      assert.equal((await call('GET', path, { headers: forged })).status, 403, path);
    }
    assert.equal((await call('GET', '/shop/menu', { headers: { 'x-shop': 'khong-co-quan' } })).status, 404);
    assert.deepEqual(await snapshot(shopA.id), before);
  });

  await t.test('cùng lời gọi đó, chủ quán A làm được', async () => {
    const broken = [];
    for (const [name, path, body, , mode] of attacks) {
      const res = await call(name.split(' ')[0], path, { body, headers: shopA.headers });
      const ok = res.status < 300 || (res.status === 409 && mode !== undefined) || (mode === 'conflict' && res.status < 500);
      if (!ok) broken.push(`${name}: ${res.status} ${JSON.stringify(res.body).slice(0, 200)}`);
    }
    assert.deepEqual(broken, []);
  });

  await t.test('database tự chặn: trong ngữ cảnh quán B không đọc, không trỏ được sang quán A', async () => {
    const asB = (work) => db.runInShop({ shopId: shopB.id, chosen: true }, work);
    assert.deepEqual((await asB(() => db.query('SELECT id FROM products WHERE id = $1', [a.product]))).rows, []);
    assert.equal((await asB(() => db.query('UPDATE products SET base_price = 1 WHERE id = $1', [a.product]))).rowCount, 0);
    await assert.rejects(asB(() => db.query("INSERT INTO categories (name, shop_id) VALUES ('x', $1)", [shopA.id])), { code: '42501' });
    await assert.rejects(asB(() => db.query('INSERT INTO pos_combo_items (combo_id, product_id, quantity) VALUES ($1, $1, 1)', [a.product])),
      (err) => ['23503', '23514'].includes(err.code));
    // Chưa chọn quán thì không thấy gì.
    assert.deepEqual((await db.runInShop({ shopId: '', chosen: false }, () => db.query('SELECT id FROM products'))).rows, []);
  });
});
