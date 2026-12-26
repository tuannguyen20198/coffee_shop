// Báo tin trực tiếp qua WebSocket (docs/api.md mục "Báo tin trực tiếp").
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { setTimeout: sleep } = require('node:timers/promises');
const WebSocket = require('ws');
const { signAccessToken } = require('../src/services/tokens');
const liveHub = require('../src/services/liveHub');
const { CLOSE_TOKEN_EXPIRED } = require('../src/routes/liveRoutes');
const { startServer, dbSkip, closeDb, newCustomer, cart, auth } = require('./helpers');

after(closeDb);

// Nối kênh. Được nhận: { ws, next(), inbox }; bị từ chối ở bước bắt tay: { status, body }.
function connect(t, url, headers = {}) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(url, { headers });
    const inbox = [];
    const waiters = [];
    ws.on('message', (raw) => {
      const msg = JSON.parse(raw.toString());
      const waiter = waiters.shift();
      if (waiter) waiter(msg);
      else inbox.push(msg);
    });
    ws.once('open', () => {
      t.after(() => ws.terminate());
      const next = (ms = 3000) => new Promise((ok, fail) => {
        if (inbox.length) return ok(inbox.shift());
        const timer = setTimeout(() => fail(new Error('Chờ tin quá lâu')), ms);
        waiters.push((msg) => { clearTimeout(timer); ok(msg); });
      });
      resolve({ ws, next, inbox });
    });
    ws.once('unexpected-response', (req, res) => {
      let text = '';
      res.on('data', (c) => { text += c; });
      res.on('end', () => resolve({ status: res.statusCode, body: JSON.parse(text) }));
    });
    ws.once('error', reject);
  });
}

const statusMsg = (code, status) => ({ type: 'order_status', data: { order_code: code, status } });

test('tin gửi xuống chỉ có mã đơn và trạng thái', () => {
  assert.deepEqual(JSON.parse(liveHub.statusMessage({ order_code: 'CPG-0006', status: 'ready', total: 85000 })),
    statusMsg('CPG-0006', 'ready'));
});

test('thiếu vé, vé sai, vé hết hạn → từ chối 401 ngay lúc nối; địa chỉ lạ → 404; gọi thường → 426', async (t) => {
  const call = await startServer(t);
  const url = `${call.wsBase}/orders/CPG-0001/live`;
  const expired = signAccessToken({ id: 1, role: 'customer' }, new Date(Date.now() - 16 * 60_000)).token;
  for (const headers of [{}, { authorization: 'Bearer abc.def.ghi' }, { authorization: `Bearer ${expired}` }]) {
    const res = await connect(t, url, headers);
    assert.equal(res.status, 401, JSON.stringify(headers));
    assert.equal(res.body.error.code, 'UNAUTHENTICATED');
  }
  assert.equal((await connect(t, `${call.wsBase}/orders/CPG-0001/khac`)).status, 404);

  const plain = await call('GET', '/orders/CPG-0001/live');
  assert.equal(plain.status, 426);
  assert.equal(plain.body.error.code, 'UPGRADE_REQUIRED');
});

test('nhân viên đổi trạng thái đơn của Lan: Lan nhận tin, Bảo không nhận', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer();
  const bao = await newCustomer();
  const staff = await newCustomer(0, 'staff');
  const place = async (id) => (await call('POST', '/orders', { body: cart(), headers: auth(id) })).body.data.order_code;
  const lanOrder = await place(lan);
  const baoOrder = await place(bao);
  const channel = (code) => `${call.wsBase}/orders/${code}/live`;

  // Mỗi người nối kênh đơn của mình, nhận ngay trạng thái hiện tại.
  const lanLive = await connect(t, channel(lanOrder), auth(lan));
  const baoLive = await connect(t, channel(baoOrder), auth(bao));
  assert.deepEqual(await lanLive.next(), statusMsg(lanOrder, 'placed'));
  assert.deepEqual(await baoLive.next(), statusMsg(baoOrder, 'placed'));

  // Bảo không nối được vào kênh đơn của Lan (404 như đơn không có); nhân viên không có kênh này (403).
  const baoPeek = await connect(t, channel(lanOrder), auth(bao));
  assert.equal(baoPeek.status, 404);
  assert.equal(baoPeek.body.error.code, 'ORDER_NOT_FOUND');
  assert.equal((await connect(t, channel(lanOrder), auth(staff))).status, 403);

  const res = await call('POST', `/orders/${lanOrder}/status`, { body: { status: 'preparing' }, headers: auth(staff) });
  assert.equal(res.status, 200);
  assert.deepEqual(await lanLive.next(), statusMsg(lanOrder, 'preparing'));
  await sleep(300);
  assert.deepEqual(baoLive.inbox, [], 'Bảo không được nhận tin đơn của Lan');

  // Gửi lại đúng trạng thái đang có: không đổi gì, không báo.
  await call('POST', `/orders/${lanOrder}/status`, { body: { status: 'preparing' }, headers: auth(staff) });
  await sleep(300);
  assert.deepEqual(lanLive.inbox, []);
});

test('mất kết nối rồi nối lại: nhận ngay trạng thái hiện tại của đơn', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer();
  const staff = await newCustomer(0, 'staff');
  const code = (await call('POST', '/orders', { body: cart(), headers: auth(lan) })).body.data.order_code;
  const channel = `${call.wsBase}/orders/${code}/live`;

  const first = await connect(t, channel, auth(lan));
  assert.deepEqual(await first.next(), statusMsg(code, 'placed'));
  first.ws.terminate(); // mất mạng
  while (liveHub.listenerCount(code) > 0) await sleep(10);

  // Trong lúc mất kết nối, quán pha xong.
  await call('POST', `/orders/${code}/status`, { body: { status: 'preparing' }, headers: auth(staff) });
  await call('POST', `/orders/${code}/status`, { body: { status: 'ready' }, headers: auth(staff) });

  const again = await connect(t, channel, auth(lan));
  assert.deepEqual(await again.next(), statusMsg(code, 'ready'));

  // Giao ở quầy (việc 14) cũng báo tin.
  await call('POST', `/orders/${code}/pickup`, { body: {}, headers: auth(staff) });
  assert.deepEqual(await again.next(), statusMsg(code, 'picked_up'));
});

test('vé hết hạn khi đang nối → server đóng kênh với mã 4401', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const lan = await newCustomer();
  const code = (await call('POST', '/orders', { body: cart(), headers: auth(lan) })).body.data.order_code;
  // Vé ký cách đây 15 phút trừ 2 giây: còn sống 1–2 giây (hạn làm tròn xuống theo giây).
  const almost = signAccessToken({ id: lan, role: 'customer' }, new Date(Date.now() - 15 * 60_000 + 2000)).token;

  const live = await connect(t, `${call.wsBase}/orders/${code}/live`, { authorization: `Bearer ${almost}` });
  assert.deepEqual(await live.next(), statusMsg(code, 'placed'));
  const [closeCode] = await new Promise((resolve) => live.ws.once('close', (...args) => resolve(args)));
  assert.equal(closeCode, CLOSE_TOKEN_EXPIRED);
});
