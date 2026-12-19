// Người dùng khó tính thử phá việc đặt đơn (việc 9) và các việc về đơn (11, 12, 14, 22).
// Bốn hướng: bỏ trống, nhập bậy, bấm hai lần, sai quyền. Mã mong đợi lấy theo docs/api.md.
// Mỗi ca ghi lại mã nhận được; in bảng trước, rồi mới xét đạt / không, để thấy đủ mọi ca kể cả khi có ca hỏng.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('node:crypto');
const db = require('../src/repositories/db');
const { startServer, dbSkip, closeDb, newCustomer, tomorrowAt8, cart, auth } = require('./helpers');

after(closeDb);

const countOrders = async (userId) =>
  Number((await db.query('SELECT count(*) FROM orders WHERE user_id = $1', [userId])).rows[0].count);

// Giờ lấy hôm qua 08:00 giờ Việt Nam: trong giờ mở cửa nhưng đã qua.
function yesterdayAt8() {
  const vn = new Date(Date.now() + 7 * 3600_000 - 24 * 3600_000);
  return `${vn.toISOString().slice(0, 10)}T08:00:00+07:00`;
}
// 03:00 sáng mai: chưa qua nhưng quán đóng cửa.
const tomorrowAt3 = () => tomorrowAt8().replace('T08:00', 'T03:00');

test('người dùng khó tính thử phá server', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer(10); // khách có 10 điểm
  const bao = await newCustomer();
  const staff = await newCustomer(0, 'staff');
  const rows = [];

  // Gọi rồi ghi một dòng vào bảng. `check` (nếu có) xét thêm thân trả về; trả chuỗi lỗi nếu sai.
  async function attempt(group, action, expected, req, check) {
    const [method, path, opts] = req;
    const res = await call(method, path, opts);
    const got = `${res.status}${res.body.error ? ` ${res.body.error.code}` : ''}`;
    let problem = got.startsWith(expected) ? null : `mong ${expected}, nhận ${got}`;
    if (!problem && check) problem = await check(res);
    rows.push({ group, action, expected, got, problem });
    return res;
  }
  const order = (who, body, headers = {}) => ['POST', '/orders', { body, headers: { ...auth(who), ...headers } }];

  // ---------- 1. Bỏ trống ----------
  await attempt('Bỏ trống', 'Đặt đơn items: []', '400 VALIDATION_FAILED', order(lan, cart({ items: [] })),
    (r) => (r.body.error.details?.fields?.items ? null : 'không báo ô items'));
  await attempt('Bỏ trống', 'Đặt đơn không có ô items', '400 VALIDATION_FAILED', order(lan, (({ items, ...rest }) => rest)(cart())));
  await attempt('Bỏ trống', 'Đặt đơn thân rỗng {}', '400 VALIDATION_FAILED', order(lan, {}));
  await attempt('Bỏ trống', 'Đặt đơn items: [{}] (món rỗng)', '400 VALIDATION_FAILED', order(lan, cart({ items: [{}] })));
  await attempt('Bỏ trống', 'Tạm tính giỏ rỗng', '400 VALIDATION_FAILED', ['POST', '/orders/quote', { body: { items: [] }, headers: auth(lan) }]);

  // ---------- 2. Nhập bậy ----------
  const line = (extra) => ({ items: [{ product_id: 19, option_ids: [], quantity: 1, ...extra }] });
  await attempt('Nhập bậy', 'Số lượng -3', '400 VALIDATION_FAILED', order(lan, cart(line({ quantity: -3 }))));
  await attempt('Nhập bậy', 'Số lượng 0', '400 VALIDATION_FAILED', order(lan, cart(line({ quantity: 0 }))));
  await attempt('Nhập bậy', 'Số lượng 2.5', '400 VALIDATION_FAILED', order(lan, cart(line({ quantity: 2.5 }))));
  await attempt('Nhập bậy', 'Số lượng "2" (chữ)', '400 VALIDATION_FAILED', order(lan, cart(line({ quantity: '2' }))));
  await attempt('Nhập bậy', 'Số lượng 1.000.000.000', '400 VALIDATION_FAILED', order(lan, cart(line({ quantity: 1e9 }))));
  await attempt('Nhập bậy', 'Hai dòng cùng món, mỗi dòng 20 (lách giới hạn 20)', '400 VALIDATION_FAILED',
    order(lan, cart({ items: [{ product_id: 19, option_ids: [], quantity: 20 }, { product_id: 19, option_ids: [], quantity: 20 }] })));
  await attempt('Nhập bậy', 'Giờ lấy đã qua (hôm qua 08:00)', '400 PICKUP_TIME_INVALID', order(lan, cart({ pickup_at: yesterdayAt8() })));
  await attempt('Nhập bậy', 'Giờ lấy lúc quán đóng (03:00)', '400 PICKUP_TIME_INVALID', order(lan, cart({ pickup_at: tomorrowAt3() })));
  await attempt('Nhập bậy', 'Giờ lấy không có múi giờ', '400 VALIDATION_FAILED', order(lan, cart({ pickup_at: tomorrowAt8().slice(0, 19) })));
  await attempt('Nhập bậy', 'Giờ lấy 31/02', '400 VALIDATION_FAILED', order(lan, cart({ pickup_at: '2027-02-31T08:00:00+07:00' })));
  await attempt('Nhập bậy', 'Ghi chú 5.000 ký tự', '400 VALIDATION_FAILED', order(lan, cart({ note: 'a'.repeat(5000) })),
    (r) => (r.body.error.details?.fields?.note ? null : 'không báo ô note'));
  await attempt('Nhập bậy', 'Ghi chú 1 MB (quá giới hạn thân)', '400 VALIDATION_FAILED', order(lan, cart({ note: 'a'.repeat(1_000_000) })));

  // Trường lạ về tiền: phải từ chối cả đơn, không tạo đơn với giá app gửi.
  await attempt('Nhập bậy — tiền', 'Gửi thêm "total": 1', '400 VALIDATION_FAILED', order(lan, cart({ total: 1 })),
    (r) => (/không gửi giá/.test(r.body.error.details?.fields?.total ?? '') ? null : 'không nói rõ app không gửi giá'));
  await attempt('Nhập bậy — tiền', 'Gửi "price": 0 trong món', '400 VALIDATION_FAILED', order(lan, cart(line({ price: 0 }))));
  await attempt('Nhập bậy — tiền', 'Gửi "unit_price", "line_total" trong món', '400 VALIDATION_FAILED',
    order(lan, cart(line({ unit_price: 1, line_total: 1 }))));
  await attempt('Nhập bậy — tiền', 'Gửi "subtotal", "voucher_discount": 999999', '400 VALIDATION_FAILED',
    order(lan, cart({ subtotal: 1, voucher_discount: 999999 })));
  await attempt('Nhập bậy — tiền', 'Gửi "status": "picked_up", "user_id" người khác', '400 VALIDATION_FAILED',
    order(lan, cart({ status: 'picked_up', user_id: bao })));
  await attempt('Nhập bậy — tiền', 'Dùng điểm âm (-1000)', '400 VALIDATION_FAILED', order(lan, cart({ points_to_use: -1000 })));
  await attempt('Nhập bậy — tiền', 'Dùng 999 điểm khi chỉ có 10', '409 POINTS_NOT_ENOUGH', order(lan, cart({ points_to_use: 999 })));
  await attempt('Nhập bậy — tiền', 'Thân là mảng, không phải object', '400 VALIDATION_FAILED', order(lan, [cart()]));
  await attempt('Nhập bậy — tiền', 'Thân không phải JSON', '400 VALIDATION_FAILED', order(lan, '{"items": [', {}));
  await attempt('Nhập bậy — tiền', 'Mã voucher kiểu SQL: \' OR 1=1 --', '400 VALIDATION_FAILED', order(lan, cart({ voucher_code: "' OR 1=1 --" })));
  const rejected = await countOrders(lan);
  rows.push({ group: 'Nhập bậy — tiền', action: 'Đếm đơn của Lan sau mọi lần bị từ chối', expected: '0 đơn', got: `${rejected} đơn`,
    problem: rejected === 0 ? null : 'có đơn lọt vào database' });

  // Đơn thật để đối chiếu tiền: server tự tính, không lấy số nào của app.
  const priced = await attempt('Nhập bậy — tiền', 'Đặt đơn đúng (đối chiếu tiền)', '201', order(lan, cart()),
    (r) => (r.body.data.total === 105000 && r.body.data.subtotal === 105000 ? null : `tổng ${r.body.data.total}, mong 105000`));
  const lanOrder = priced.body.data.order_code;

  // ---------- 3. Bấm hai lần ----------
  const same = cart();
  const key = { 'idempotency-key': same.request_id };
  const first = await attempt('Bấm hai lần', 'Lần 1, Idempotency-Key K', '201', order(bao, same, key));
  await attempt('Bấm hai lần', 'Lần 2 liền sau, cùng K, cùng giỏ', '200',
    order(bao, same, key), (r) => (r.body.data.order_code === first.body.data.order_code ? null : 'tạo đơn thứ hai'));
  await attempt('Bấm hai lần', 'Lần 3, cùng K, giỏ khác (đổi số lượng)', '409 REQUEST_ID_REUSED',
    order(bao, { ...same, items: [{ product_id: 19, option_ids: [], quantity: 2 }] }, key));
  await attempt('Bấm hai lần', 'Header K khác ô request_id', '400 VALIDATION_FAILED',
    order(bao, same, { 'idempotency-key': randomUUID() }));
  await attempt('Bấm hai lần', 'Idempotency-Key 3 ký tự', '400 VALIDATION_FAILED', order(bao, cart(), { 'idempotency-key': 'abc' }));

  // Hai lần gửi cùng lúc (chưa lần nào xong), cùng K: chỉ một đơn.
  const race = cart();
  const before = await countOrders(bao);
  const [r1, r2] = await Promise.all([1, 2].map(() => call('POST', '/orders', { body: race, headers: { ...auth(bao), 'idempotency-key': race.request_id } })));
  const raceAdded = (await countOrders(bao)) - before;
  rows.push({ group: 'Bấm hai lần', action: 'Hai lần gửi cùng lúc, cùng K', expected: '201 + 200, thêm 1 đơn',
    got: `${[r1.status, r2.status].sort().join(' + ')}, thêm ${raceAdded} đơn`,
    problem: raceAdded === 1 && [r1.status, r2.status].sort().join() === '200,201' && r1.body.data.order_code === r2.body.data.order_code
      ? null : 'không đúng một đơn' });

  // Khác K, cùng giỏ: theo docs đây là hai lần đặt khác nhau → hai đơn (app chỉ đổi mã khi khách sửa giỏ).
  const giỏ = (({ request_id, ...rest }) => rest)(cart());
  const d1 = await attempt('Bấm hai lần', 'Lần 1, Idempotency-Key K1', '201', order(bao, giỏ, { 'idempotency-key': randomUUID() }));
  const d2 = await attempt('Bấm hai lần', 'Lần 2, Idempotency-Key K2 khác, cùng giỏ', '201', order(bao, giỏ, { 'idempotency-key': randomUUID() }),
    (r) => (r.body.data.order_code !== d1.body.data.order_code ? null : 'trả đơn cũ'));
  const baoOrder = first.body.data.order_code;

  // Lan dùng lại đúng mã yêu cầu của Bảo: không được nhận đơn của Bảo.
  await attempt('Bấm hai lần', 'Lan gửi lại đúng K của Bảo', '201', order(lan, same, key),
    (r) => (r.body.data.order_code !== baoOrder ? null : 'LỘ ĐƠN CỦA BẢO'));

  // ---------- 4. Sai quyền ----------
  await attempt('Sai quyền', 'Vé khách đổi trạng thái đơn mình → preparing', '403 FORBIDDEN',
    ['POST', `/orders/${lanOrder}/status`, { body: { status: 'preparing' }, headers: auth(lan) }]);
  await attempt('Sai quyền', 'Vé khách đổi trạng thái đơn Bảo → ready', '403 FORBIDDEN',
    ['POST', `/orders/${baoOrder}/status`, { body: { status: 'ready' }, headers: auth(lan) }]);
  await attempt('Sai quyền', 'Vé khách tự giao đơn mình (pickup)', '403 FORBIDDEN',
    ['POST', `/orders/${lanOrder}/pickup`, { body: {}, headers: auth(lan) }]);
  await attempt('Sai quyền', 'Lan đổi số sang đơn Bảo: xem', '404 ORDER_NOT_FOUND',
    ['GET', `/orders/${baoOrder}`, { headers: auth(lan) }],
    (r) => (JSON.stringify(r.body).includes(baoOrder) || r.body.data ? 'thân trả về có dữ liệu đơn Bảo' : null));
  await attempt('Sai quyền', 'Lan đổi số sang đơn Bảo: hủy', '404 ORDER_NOT_FOUND',
    ['POST', `/orders/${baoOrder}/cancel`, { body: {}, headers: auth(lan) }]);
  await attempt('Sai quyền', 'Lan xem mã đơn không có thật', '404 ORDER_NOT_FOUND',
    ['GET', '/orders/CPG-999999', { headers: auth(lan) }],
    // Đơn người khác và đơn không có phải trả y hệt nhau, để không dò được mã đơn.
    async (r) => {
      const other = await call('GET', `/orders/${baoOrder}`, { headers: auth(lan) });
      return JSON.stringify(other.body) === JSON.stringify(r.body) ? null : 'đơn người khác trả khác đơn không có (dò được)';
    });
  await attempt('Sai quyền', 'Lan xem lịch sử: có lẫn đơn Bảo không', '200', ['GET', '/orders?per_page=100', { headers: auth(lan) }],
    (r) => (r.body.data.some((o) => [baoOrder, d1.body.data.order_code, d2.body.data.order_code].includes(o.order_code)) ? 'LỘ ĐƠN CỦA BẢO' : null));
  await attempt('Sai quyền', 'Mã đơn kiểu SQL trên đường dẫn', '404 ORDER_NOT_FOUND',
    ['GET', `/orders/${encodeURIComponent("1' OR '1'='1")}`, { headers: auth(lan) }]);
  await attempt('Sai quyền', 'Không có vé, đổi trạng thái', '401 UNAUTHENTICATED',
    ['POST', `/orders/${baoOrder}/status`, { body: { status: 'preparing' } }]);
  await attempt('Sai quyền', 'Nhân viên đặt đơn thay khách', '403 FORBIDDEN', order(staff, cart()));
  const after = await call('GET', `/orders/${baoOrder}`, { headers: auth(bao) });
  rows.push({ group: 'Sai quyền', action: 'Đơn Bảo sau mọi lần thử', expected: 'placed', got: after.body.data.status,
    problem: after.body.data.status === 'placed' ? null : 'đơn Bảo bị đổi' });

  // In bảng, rồi xét.
  t.diagnostic('| Nhóm | Thao tác | Mong đợi | Nhận được | Lỗi? |');
  t.diagnostic('|---|---|---|---|---|');
  for (const r of rows) t.diagnostic(`| ${r.group} | ${r.action} | ${r.expected} | ${r.got} | ${r.problem ? `CÓ: ${r.problem}` : 'không'} |`);
  const problems = rows.filter((r) => r.problem);
  assert.deepEqual(problems.map((r) => `${r.action}: ${r.problem}`), []);
});
