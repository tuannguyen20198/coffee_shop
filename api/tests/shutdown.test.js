// Dừng server gọn khi nhận SIGTERM / SIGINT (src/shutdown.js). Không cần database.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const path = require('node:path');
const { spawn } = require('node:child_process');
const { createShutdown, CLOSE_GOING_AWAY } = require('../src/shutdown');

function listen(handler) {
  const server = http.createServer(handler);
  return new Promise((resolve) => server.listen(0, '127.0.0.1', () => resolve(server)));
}

test('SIGTERM: đóng kênh WebSocket 1001, chờ lần gọi đang dở, đóng database, thoát mã 0', async () => {
  let release;
  const server = await listen((req, res) => {
    release = () => res.end('xong'); // lần gọi đang dở: trả lời sau khi đã nhận SIGTERM
  });
  const port = server.address().port;
  const pending = new Promise((resolve) => {
    http.get({ port, host: '127.0.0.1', path: '/' }, (res) => {
      let body = '';
      res.on('data', (c) => { body += c; });
      res.on('end', () => resolve(body));
    });
  });
  while (!release) await new Promise((r) => setTimeout(r, 5));

  const closed = [];
  const wss = { clients: new Set([{ close: (code) => closed.push(code) }]) };
  const calls = [];
  const exited = new Promise((resolve) => {
    const shutdown = createShutdown({
      server,
      wss,
      closeDb: async () => calls.push('db'),
      log: () => {},
      exit: resolve,
    });
    shutdown('SIGTERM');
    shutdown('SIGTERM'); // lần hai bị bỏ qua
  });

  assert.deepEqual(closed, [CLOSE_GOING_AWAY]);
  assert.equal(server.listening, false, 'thôi nhận kết nối mới');
  release();
  assert.equal(await pending, 'xong', 'lần gọi đang dở vẫn được trả lời');
  assert.equal(await exited, 0);
  assert.deepEqual(calls, ['db']);
});

test('kết nối treo quá hạn: thoát luôn mã 1', async () => {
  const server = await listen(() => {}); // không bao giờ trả lời
  const port = server.address().port;
  const req = http.get({ port, host: '127.0.0.1', path: '/' });
  req.on('error', () => {});
  await new Promise((r) => setTimeout(r, 50));

  const code = await new Promise((resolve) => {
    createShutdown({ server, wss: null, closeDb: async () => {}, timeoutMs: 200, log: () => {}, exit: resolve })('SIGTERM');
  });
  assert.equal(code, 1);
  req.destroy();
  server.closeAllConnections();
});

test('chạy thật `node src/server.js` rồi gửi SIGTERM (như docker stop): dừng ngay, mã 0', async () => {
  const port = 40000 + Math.floor(Math.random() * 20000);
  const child = spawn(process.execPath, [path.join(__dirname, '..', 'src', 'server.js')], {
    env: { PATH: process.env.PATH, PORT: String(port), HOST: '127.0.0.1', AUTH_SECRET: 'khoa-chi-de-thu-dung-server-0123456789',
      // Server kiểm DATABASE_URL lúc khởi động; bài này không gọi database nên địa chỉ giả là đủ.
      DATABASE_URL: 'postgres://khong-dung:khong-dung@127.0.0.1:1/khong-dung' },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  let out = '';
  child.stdout.on('data', (c) => { out += c; });
  child.stderr.on('data', (c) => { out += c; });
  const exited = new Promise((resolve) => child.on('exit', (code, signal) => resolve({ code, signal })));

  for (let i = 0; i < 100 && !out.includes('đang chạy'); i++) await new Promise((r) => setTimeout(r, 50));
  const health = await fetch(`http://127.0.0.1:${port}/api/v1/health`);
  assert.equal(health.status, 200);

  const started = Date.now();
  child.kill('SIGTERM');
  const { code, signal } = await exited;
  assert.equal(signal, null, `phải tự thoát, không bị giết. Log: ${out}`);
  assert.equal(code, 0, out);
  assert.ok(Date.now() - started < 2000, 'dừng trong vòng 2 giây');
  assert.match(out, /Nhận SIGTERM/);
  assert.match(out, /Đã dừng server\./);
});
