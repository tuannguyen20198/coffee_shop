// Dùng chung cho test: mở server ở cổng tạm, gọi JSON, biết có database để chạy test thật không.
const { randomUUID } = require('node:crypto');
const { Client } = require('pg');

// Khóa ký vé riêng cho test (chỉ đặt khi chưa có); phải đặt trước khi nạp server.
process.env.AUTH_SECRET ||= 'khoa-ky-ve-chi-dung-cho-test-0123456789';
process.env.CAFE_ROUTES = 'on'; // test vẫn giữ các việc của app cà phê

const app = require('../src/server');
const { signAccessToken } = require('../src/services/tokens');
const db = require('../src/repositories/db');
const { attachLive } = require('../src/routes/liveRoutes');

db.allowSystem(); // test chuẩn bị và kiểm dữ liệu ngoài request

// Test cần database chỉ chạy khi có DATABASE_URL (trỏ vào database thử đã nạp dữ liệu mẫu).
const dbSkip = process.env.DATABASE_URL ? false : 'cần DATABASE_URL trỏ vào database thử';

async function startServer(t) {
  const server = app.listen(0);
  attachLive(server);
  t.after(() => server.close());
  await new Promise((resolve) => server.once('listening', resolve));
  const base = `http://127.0.0.1:${server.address().port}/api/v1`;
  call.wsBase = base.replace(/^http/, 'ws'); // địa chỉ kênh WebSocket của server thử
  return call;
  async function call(method, path, { body, headers } = {}) {
    const res = await fetch(base + path, {
      method,
      headers: { 'content-type': 'application/json', ...headers },
      body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
    });
    return { status: res.status, body: await res.json() };
  }
}

// Các bài đo doanh thu / tồn kho / tiền trong ca dùng chung bảng đơn, mà file test chạy song song.
// Bài nào bán hàng thì giữ khóa này tới khi xong (khóa tự nhả khi đóng kết nối).
async function exclusiveSales(t) {
  const client = new Client({ connectionString: process.env.DATABASE_URL });
  await client.connect();
  t.after(() => client.end());
  await client.query("SELECT pg_advisory_lock(hashtext('test.sales'))");
}

// 08:00 sáng mai giờ Việt Nam: luôn trong giờ mở cửa và sau bây giờ.
function tomorrowAt8() {
  const vn = new Date(Date.now() + 7 * 3600_000 + 24 * 3600_000);
  return `${vn.toISOString().slice(0, 10)}T08:00:00+07:00`;
}

// Tạo một khách mới (kèm số điểm ban đầu) để mỗi lần chạy test ra cùng kết quả.
async function newCustomer(points = 0, role = 'customer') {
  const { rows } = await db.query('INSERT INTO users (email, role) VALUES ($1, $2) RETURNING id', [
    `test-${randomUUID()}@example.com`,
    role,
  ]);
  const id = rows[0].id;
  if (role !== 'customer') await db.query('INSERT INTO shop_members (user_id, role) VALUES ($1, $2)', [id, role]);
  // Nhân viên thử có đủ quyền như nhân viên cũ sau migration 020.
  if (role === 'staff') {
    await db.query("INSERT INTO pos_permissions (user_id, permission) SELECT $1, unnest(ARRAY['sell','tables','online','kitchen','shift','debt_sell','debt_collect'])", [id]);
  }
  if (points > 0) {
    await db.query(
      "INSERT INTO point_history (user_id, points_change, balance_after, reason) VALUES ($1, $2, $2, 'adjust')",
      [id, points],
    );
  }
  return id;
}

// Giỏ giống ví dụ trong docs/api.md: 2 × Cà phê muối M/ít đá/ít đường + 1 × Bánh tiramisu = 105.000đ.
const cart = (extra = {}) => ({
  request_id: randomUUID(),
  items: [
    { product_id: 4, option_ids: [28, 26, 31], quantity: 2 },
    { product_id: 19, option_ids: [], quantity: 1 },
  ],
  pickup_at: tomorrowAt8(),
  payment_method: 'cash',
  ...extra,
});

// Header đăng nhập cho người dùng id (server lấy vai trò từ database, không từ vé).
const auth = (id) => ({ authorization: `Bearer ${signAccessToken({ id, role: 'customer' }).token}` });

module.exports = { exclusiveSales, startServer, dbSkip, closeDb: db.close, newCustomer, tomorrowAt8, cart, auth };
