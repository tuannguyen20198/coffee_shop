// Báo tin trực tiếp qua WebSocket: ws://<máy chủ>/api/v1/orders/{order_code}/live (docs/api.md mục "Báo tin trực tiếp").
// Ở đây chỉ nhận kết nối và kiểm vé, kiểm đơn của ai; giữ kết nối và gửi tin ở services/liveHub.js.
const http = require('node:http');
const express = require('express');
const { WebSocketServer } = require('ws');
const { isOrderCode } = require('./orderValidation');
const userRepository = require('../repositories/userRepository');
const orderRepository = require('../repositories/orderRepository');
const { readAccessToken } = require('../services/tokens');
const liveHub = require('../services/liveHub');
const posHub = require('../services/posHub');
const db = require('../repositories/db');
const config = require('../config');
const { contextFor, roleFor, assertOpen } = require('../services/shopService');
const { AppError, unauthenticated, notFound, internalError, toBody } = require('../errors');
const { orderNotFound } = require('../services/orderLifecycleService');

const LIVE_PATH = /^\/api\/v1\/orders\/([^/]+)\/live$/;
const POS_PATH = '/api/v1/pos/live';
const POS_AUTH_MS = 5_000; // nối xong phải gửi vé trong khoảng này
const CLOSE_FORBIDDEN = 4403;
const HEARTBEAT_MS = 30_000; // ping mỗi 30 giây; không trả pong trước lần sau thì coi như đã mất
const CLOSE_TOKEN_EXPIRED = 4401; // mã đóng kênh khi vé hết hạn: app đổi vé rồi nối lại

const router = express.Router();

// Gọi thường (không xin nâng lên WebSocket, ví dụ bấm Try it out ở /docs) → 426.
router.get('/orders/:orderCode/live', (req, res, next) => {
  next(new AppError(426, 'UPGRADE_REQUIRED', 'Địa chỉ này là kênh WebSocket, cần nối bằng app.'));
});

// Từ chối ngay ở bước bắt tay: trả HTTP thường với khuôn lỗi chung rồi đóng.
function reject(socket, err) {
  const body = JSON.stringify(toBody(err));
  socket.end(
    `HTTP/1.1 ${err.status} ${http.STATUS_CODES[err.status]}\r\n` +
      'Content-Type: application/json; charset=utf-8\r\n' +
      `Content-Length: ${Buffer.byteLength(body)}\r\n` +
      'Connection: close\r\n\r\n' +
      body,
  );
}

// Kiểm theo cùng thứ tự với các việc khác: vé → vai trò → đơn của ai. Trả { orderCode, expiresAt } hoặc ném AppError.
async function authorize(req) {
  const orderCode = LIVE_PATH.exec(new URL(req.url, 'http://localhost').pathname)?.[1];
  if (!orderCode || !config.cafeRoutes) throw notFound();

  const match = /^Bearer ([A-Za-z0-9._~+/=-]+)$/.exec(req.headers.authorization || '');
  const token = match && readAccessToken(match[1]);
  if (!token) throw unauthenticated();
  const user = await userRepository.findActiveById(token.userId);
  if (!user) throw unauthenticated();
  if ((await roleFor(user.id)) !== 'customer') throw new AppError(403, 'FORBIDDEN', 'Tài khoản của bạn không làm được việc này.');

  // Mã sai dạng hay đơn người khác: 404 như đơn không có (giống việc 11).
  if (!isOrderCode(orderCode)) throw orderNotFound();
  const order = await orderRepository.findByCode(orderCode);
  if (!order || order.user_id !== user.id) throw orderNotFound();
  return { orderCode, expiresAt: token.expiresAt, shopId: db.currentShop().shopId };
}

async function onConnection(ws, { orderCode, expiresAt }) {
  ws.isAlive = true;
  ws.on('pong', () => { ws.isAlive = true; });
  ws.on('error', () => ws.terminate());
  ws.on('message', () => {}); // khách không cần gửi gì lên; tin gửi lên bị bỏ qua

  // Vào kênh trước rồi mới đọc trạng thái: đơn có đổi ngay lúc này thì vẫn nhận được tin đổi.
  liveHub.join(orderCode, ws);
  const expiryTimer = setTimeout(() => ws.close(CLOSE_TOKEN_EXPIRED, 'Ve da het han'), expiresAt - Date.now());
  expiryTimer.unref();
  ws.on('close', () => {
    clearTimeout(expiryTimer);
    liveHub.leave(orderCode, ws);
  });

  // Mới nối (hay nối lại sau khi mất mạng): gửi ngay trạng thái hiện tại.
  try {
    const order = await orderRepository.findByCode(orderCode);
    if (order) liveHub.send(ws, liveHub.statusMessage(order));
  } catch (err) {
    console.error(err);
    ws.close(1011, 'Loi may chu');
  }
}

// Kênh của quầy. Trình duyệt không gửi được header khi mở WebSocket nên vé là tin nhắn đầu tiên
// (không đưa vé lên địa chỉ, vì địa chỉ hay bị ghi log).
function onPosConnection(ws, slug) {
  ws.isAlive = true;
  ws.on('pong', () => { ws.isAlive = true; });
  ws.on('error', () => ws.terminate());
  let timer = setTimeout(() => ws.close(CLOSE_TOKEN_EXPIRED, 'Thieu ve'), POS_AUTH_MS);
  timer.unref();
  ws.on('close', () => {
    clearTimeout(timer);
    posHub.leave(ws);
  });
  ws.once('message', async (data) => {
    clearTimeout(timer);
    try {
      const token = readAccessToken(String(data));
      const user = token && (await userRepository.findActiveById(token.userId));
      if (!user) return ws.close(CLOSE_TOKEN_EXPIRED, 'Ve khong dung');
      const shop = await contextFor(slug);
      const role = await db.runInShop(shop, () => roleFor(user.id));
      if (role === 'customer') return ws.close(CLOSE_FORBIDDEN, 'Khong duoc phep');
      try {
        await db.runInShop(shop, assertOpen);
      } catch (err) {
        if (err.code !== 'SHOP_LOCKED') throw err;
        return ws.close(CLOSE_FORBIDDEN, 'Quan bi khoa');
      }
      // Hết hạn vé thì đóng: nối lại bằng vé mới, quyền được kiểm lại.
      timer = setTimeout(() => ws.close(CLOSE_TOKEN_EXPIRED, 'Ve da het han'), token.expiresAt - Date.now());
      timer.unref();
      posHub.join(ws, shop.shopId);
    } catch (err) {
      console.error(err);
      ws.close(1011, 'Loi may chu');
    }
  });
}

// Gắn kênh vào máy chủ HTTP (gọi sau app.listen, ở server.js và trong test).
function attachLive(server) {
  const wss = new WebSocketServer({ noServer: true, maxPayload: 1024 });

  server.on('upgrade', (req, socket, head) => {
    socket.on('error', () => socket.destroy());
    const url = new URL(req.url, 'http://localhost');
    if (url.pathname === POS_PATH) {
      // Trình duyệt không gửi được header ở đây nên quán nằm ở ?shop=<slug>.
      return wss.handleUpgrade(req, socket, head, (ws) => onPosConnection(ws, url.searchParams.get('shop')));
    }
    contextFor(req.headers['x-shop']).then((shop) => db.runInShop(shop, () => authorize(req))).then(
      (ctx) => wss.handleUpgrade(req, socket, head, (ws) => db.runInShop({ shopId: ctx.shopId, chosen: true }, () => onConnection(ws, ctx))),
      (err) => {
        if (!(err instanceof AppError)) {
          console.error(err);
          err = internalError();
        }
        reject(socket, err);
      },
    );
  });

  // Dò kết nối chết (điện thoại mất mạng không kịp báo đóng).
  const heartbeat = setInterval(() => {
    for (const ws of wss.clients) {
      if (!ws.isAlive) { ws.terminate(); continue; }
      ws.isAlive = false;
      ws.ping();
    }
  }, HEARTBEAT_MS);
  heartbeat.unref();
  server.on('close', () => {
    clearInterval(heartbeat);
    for (const ws of wss.clients) ws.terminate();
  });
  return wss;
}

module.exports = { router, attachLive, CLOSE_TOKEN_EXPIRED };
