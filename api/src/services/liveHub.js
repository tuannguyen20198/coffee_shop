// Báo tin trực tiếp (docs/api.md mục "Báo tin trực tiếp"): giữ các kết nối WebSocket theo mã đơn.
// Chỉ chủ đơn nối được vào kênh của đơn (kiểm ở routes/liveRoutes.js), nên gửi theo mã đơn = chỉ chủ đơn nhận.
// Giữ trong bộ nhớ của một tiến trình: chạy nhiều tiến trình server thì phải đổi sang kênh chung (chưa cần).

// order_code → tập kết nối đang mở.
const channels = new Map();

// Hàm thuần: tin gửi xuống khi biết trạng thái đơn (lúc mới nối và mỗi lần đổi).
function statusMessage(order) {
  return JSON.stringify({ type: 'order_status', data: { order_code: order.order_code, status: order.status } });
}

function join(orderCode, socket) {
  if (!channels.has(orderCode)) channels.set(orderCode, new Set());
  channels.get(orderCode).add(socket);
}

function leave(orderCode, socket) {
  const set = channels.get(orderCode);
  if (!set) return;
  set.delete(socket);
  if (set.size === 0) channels.delete(orderCode);
}

function send(socket, text) {
  if (socket.readyState !== 1) return; // 1 = OPEN
  socket.send(text, (err) => {
    if (err) socket.terminate();
  });
}

// Gọi sau khi giao dịch đổi trạng thái đã ghi xong. Không bao giờ ném lỗi ra việc đang chạy.
function publishOrderStatus(order) {
  const set = channels.get(order.order_code);
  if (!set) return;
  const text = statusMessage(order);
  for (const socket of set) send(socket, text);
}

// Số kết nối đang mở của một đơn (dùng cho test).
const listenerCount = (orderCode) => channels.get(orderCode)?.size ?? 0;

module.exports = { statusMessage, join, leave, send, publishOrderStatus, listenerCount };
