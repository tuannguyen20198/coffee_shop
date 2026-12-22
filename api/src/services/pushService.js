// Thông báo đẩy qua Firebase Cloud Messaging (docs/api.md mục "Thông báo đẩy").
// Khóa tài khoản dịch vụ đọc từ file ở FIREBASE_KEY_PATH (config.firebaseKeyPath); chưa đặt thì không gửi gì.
// Không bao giờ ghi mã điện thoại hay nội dung khóa ra log; chỉ ghi số lượng.
const config = require('../config');
const pushTokenRepository = require('../repositories/pushTokenRepository');

// Firebase trả các mã lỗi này = mã điện thoại hỏng hoặc đã gỡ app → xóa khỏi danh sách.
// Lỗi khác (mạng, Firebase quá tải, khóa sai) thì giữ mã, lần sau gửi lại được.
const STALE_TOKEN_ERRORS = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

// Hàm thuần: từ kết quả từng mã, lấy ra các mã cần xóa.
function staleTokens(results) {
  return results.filter((r) => !r.ok && STALE_TOKEN_ERRORS.has(r.errorCode)).map((r) => r.token);
}

const ANDROID_CHANNEL_ID = 'order_ready';

function orderReadyMessage(orderCode) {
  return {
    title: 'CàPhê Go',
    body: `Đơn ${orderCode} của bạn đã sẵn sàng`,
    data: { type: 'order_ready', order_code: orderCode },
  };
}

// Bộ gửi thật: firebase-admin, chỉ nạp khi gửi lần đầu. Trả về kết quả từng mã: { token, ok, errorCode }.
let firebaseApp = null;
async function firebaseTransport({ tokens, title, body, data }) {
  const { initializeApp, cert } = require('firebase-admin/app');
  const { getMessaging } = require('firebase-admin/messaging');
  firebaseApp ??= initializeApp({ credential: cert(config.firebaseKeyPath) }, 'caphego-push');
  const res = await getMessaging(firebaseApp).sendEachForMulticast({
    tokens,
    notification: { title, body },
    data,
    // Kênh "order_ready" do app tạo (app/lib/push_firebase.dart); app chưa mở lần nào thì Android dùng kênh mặc định.
    android: { priority: 'high', notification: { channelId: ANDROID_CHANNEL_ID } },
  });
  return res.responses.map((r, i) => ({ token: tokens[i], ok: r.success, errorCode: r.error?.code }));
}

// Test thay bộ gửi bằng bộ giả (không gửi thật); null = trở lại bộ gửi thật.
let transport = null;
function setTransport(fn) {
  transport = fn;
}
function currentTransport() {
  if (transport) return transport;
  return config.firebaseKeyPath ? firebaseTransport : null;
}

// Gửi tới mọi điện thoại của một khách; xóa mã hỏng. Trả số mã đã gửi được, đã xóa.
async function sendToUser(userId, message) {
  const send = currentTransport();
  if (!send) return { sent: 0, removed: 0, skipped: 'no_firebase_key' };
  const tokens = await pushTokenRepository.listTokensForUser(userId);
  if (tokens.length === 0) return { sent: 0, removed: 0 };
  const results = await send({ tokens, ...message });
  const stale = staleTokens(results);
  await pushTokenRepository.removeTokens(stale);
  return { sent: results.filter((r) => r.ok).length, removed: stale.length };
}

// Gửi chạy nền: đổi trạng thái đơn không phải chờ Firebase, Firebase lỗi cũng không làm hỏng việc 22.
const inFlight = new Set();
function notifyOrderReady({ userId, orderCode }) {
  const job = sendToUser(userId, orderReadyMessage(orderCode))
    .then((r) => {
      if (r.sent || r.removed) console.log(`Thông báo đẩy đơn ${orderCode}: gửi ${r.sent} máy, bỏ ${r.removed} mã hỏng`);
    })
    .catch((err) => console.error(`Gửi thông báo đẩy đơn ${orderCode} lỗi: ${err.code || err.message}`))
    .finally(() => inFlight.delete(job));
  inFlight.add(job);
  return job;
}

// Test chờ mọi lần gửi chạy nền xong.
async function idle() {
  await Promise.all([...inFlight]);
}

module.exports = {
  notifyOrderReady, sendToUser, staleTokens, orderReadyMessage, setTransport, idle, STALE_TOKEN_ERRORS, ANDROID_CHANNEL_ID,
};
