// Phân quyền ba vai trò (mục "Phân quyền" cuối docs/api.md).
// Ba người: khách Lan, khách Bảo, nhân viên. Mỗi người thử vài việc bị cấm; Lan thử đọc và hủy đơn của Bảo.
// Vai trò lấy từ database theo mã người trong vé, không tin `role` ghi trong vé hay app gửi lên.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { signAccessToken } = require('../src/services/tokens');
const { startServer, dbSkip, closeDb, newCustomer, cart, auth } = require('./helpers');

after(closeDb);

const FORBIDDEN = { code: 'FORBIDDEN', message: 'Tài khoản của bạn không làm được việc này.' };

// In bảng: việc, người thử, mã nhận được (chạy `node --test` sẽ thấy trong phần chẩn đoán).
function report(t, rows) {
  const lines = ['| Việc | Người thử | Mã nhận được |', '|---|---|---|', ...rows.map((r) => `| ${r.job} | ${r.who} | ${r.got} |`)];
  for (const line of lines) t.diagnostic(line);
}

test('phân quyền: khách Lan, khách Bảo, nhân viên', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer();
  const bao = await newCustomer();
  const staff = await newCustomer(0, 'staff');
  const people = { 'Lan (khách)': lan, 'Bảo (khách)': bao, 'Nhân viên': staff };

  // Bảo và Lan mỗi người đặt một đơn.
  const place = async (id) => {
    const res = await call('POST', '/orders', { body: cart(), headers: auth(id) });
    assert.equal(res.status, 201, JSON.stringify(res.body));
    return res.body.data.order_code;
  };
  const baoOrder = await place(bao);
  const lanOrder = await place(lan);

  // [việc, người, cách gọi, mã mong đợi, mã lỗi mong đợi]
  const cases = [
    // Khách làm việc của nhân viên.
    ['14 Giao đơn ở quầy', 'Lan (khách)', ['POST', `/orders/${lanOrder}/pickup`, {}], 403, 'FORBIDDEN'],
    ['22 Đánh dấu đang pha', 'Lan (khách)', ['POST', `/orders/${lanOrder}/status`, { status: 'preparing' }], 403, 'FORBIDDEN'],
    ['22 Đánh dấu đang pha', 'Bảo (khách)', ['POST', `/orders/${baoOrder}/status`, { status: 'preparing' }], 403, 'FORBIDDEN'],
    // Khách đụng đơn người khác: 404 như đơn không có (docs/api.md, "Đăng nhập và quyền").
    ['11 Xem đơn của Bảo', 'Lan (khách)', ['GET', `/orders/${baoOrder}`], 404, 'ORDER_NOT_FOUND'],
    ['12 Hủy đơn của Bảo', 'Lan (khách)', ['POST', `/orders/${baoOrder}/cancel`, {}], 404, 'ORDER_NOT_FOUND'],
    ['11 Xem đơn của Lan', 'Bảo (khách)', ['GET', `/orders/${lanOrder}`], 404, 'ORDER_NOT_FOUND'],
    // Nhân viên làm việc của khách.
    ['8 Tạm tính giỏ', 'Nhân viên', ['POST', '/orders/quote', cart()], 403, 'FORBIDDEN'],
    ['9 Đặt đơn', 'Nhân viên', ['POST', '/orders', cart()], 403, 'FORBIDDEN'],
    ['10 Lịch sử đơn', 'Nhân viên', ['GET', '/orders'], 403, 'FORBIDDEN'],
    ['12 Hủy đơn của Bảo', 'Nhân viên', ['POST', `/orders/${baoOrder}/cancel`, {}], 403, 'FORBIDDEN'],
    ['6 Xóa tài khoản', 'Nhân viên', ['DELETE', '/me'], 403, 'FORBIDDEN'],
    // Việc được làm, để chắc bộ chặn không chặn nhầm.
    ['11 Xem đơn của mình', 'Lan (khách)', ['GET', `/orders/${lanOrder}`], 200, null],
    ['11 Xem đơn của Bảo', 'Nhân viên', ['GET', `/orders/${baoOrder}`], 200, null],
  ];

  const rows = [];
  for (const [job, who, [method, path, body], status, code] of cases) {
    const res = await call(method, path, { body, headers: auth(people[who]) });
    rows.push({ job, who, got: res.status + (res.body.error ? ` ${res.body.error.code}` : '') });
    assert.equal(res.status, status, `${job} / ${who}: ${JSON.stringify(res.body)}`);
    if (code === 'FORBIDDEN') assert.deepEqual(res.body.error, FORBIDDEN, `${job} / ${who}`);
    else if (code) assert.equal(res.body.error.code, code, `${job} / ${who}`);
  }

  // Lan sửa vai trò trong vé thành nhân viên (ký bằng khóa thật, như vé server cấp): server vẫn đọc vai trò
  // từ database nên vẫn là khách → 403.
  const forged = { authorization: `Bearer ${signAccessToken({ id: lan, role: 'staff' }).token}` };
  let res = await call('POST', `/orders/${lanOrder}/pickup`, { body: {}, headers: forged });
  rows.push({ job: '14 Giao đơn (vé ghi role=staff)', who: 'Lan (khách)', got: `${res.status} ${res.body.error?.code}` });
  assert.equal(res.status, 403);
  assert.equal(res.body.error.code, 'FORBIDDEN');

  // App gửi kèm "role" trong thân hay header: không có tác dụng.
  res = await call('GET', `/orders/${baoOrder}`, { headers: { ...auth(lan), 'x-role': 'staff' }, body: undefined });
  rows.push({ job: '11 Xem đơn của Bảo (header x-role: staff)', who: 'Lan (khách)', got: `${res.status} ${res.body.error?.code}` });
  assert.equal(res.status, 404);

  // Vé tự ký bằng khóa khác: 401.
  const jwt = require('jsonwebtoken');
  const fake = jwt.sign({ sub: String(lan), role: 'owner' }, 'khoa-gia-mao-khong-phai-cua-server-000000', { issuer: 'caphego-api' });
  res = await call('GET', `/orders/${baoOrder}`, { headers: { authorization: `Bearer ${fake}` } });
  rows.push({ job: '11 Xem đơn của Bảo (vé giả ghi role=owner)', who: 'Lan (khách)', got: `${res.status} ${res.body.error?.code}` });
  assert.equal(res.status, 401);

  // Đơn của Bảo vẫn nguyên sau mọi lần thử.
  res = await call('GET', `/orders/${baoOrder}`, { headers: auth(bao) });
  assert.equal(res.status, 200);
  assert.equal(res.body.data.status, 'placed');

  report(t, rows);
});

test('chưa đăng nhập: việc cần đăng nhập trả 401', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  for (const [method, path] of [['GET', '/me'], ['GET', '/orders'], ['GET', '/orders/A00001'], ['POST', '/orders/A00001/pickup']]) {
    const res = await call(method, path, { body: method === 'POST' ? {} : undefined });
    assert.equal(res.status, 401, `${method} ${path}`);
    assert.equal(res.body.error.code, 'UNAUTHENTICATED');
  }
});
