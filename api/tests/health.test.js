// Test máy chủ: mở cổng tạm ngẫu nhiên, gọi thử, rồi đóng lại.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const app = require('../src/server');

async function startServer(t) {
  const server = app.listen(0); // 0 = hệ điều hành tự chọn cổng trống
  t.after(() => server.close());
  await new Promise((resolve) => server.once('listening', resolve));
  return `http://127.0.0.1:${server.address().port}`;
}

test('GET /api/v1/health trả {"data":{"status":"ok"}}', async (t) => {
  const base = await startServer(t);
  const res = await fetch(`${base}/api/v1/health`);
  assert.equal(res.status, 200);
  assert.match(res.headers.get('content-type'), /application\/json/);
  assert.deepEqual(await res.json(), { data: { status: 'ok' } });
});

test('đường dẫn không có trả 404', async (t) => {
  const base = await startServer(t);
  const res = await fetch(`${base}/api/v1/khong-co`);
  assert.equal(res.status, 404);
});
