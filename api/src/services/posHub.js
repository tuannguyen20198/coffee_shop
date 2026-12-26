// Kênh báo tin cho quầy (/api/v1/pos/live): giữ các kết nối của nhân viên, chủ quán.
// Chỉ gửi tín hiệu "có thay đổi", không gửi dữ liệu đơn; app nhận được thì tự tải lại qua API.
// Giữ trong bộ nhớ của một tiến trình (như liveHub).
const { send } = require('./liveHub');

const sockets = new Map(); // kết nối → quán của người nối
const CHANGED = JSON.stringify({ type: 'pos_changed' });

function join(socket, shopId) {
  sockets.set(socket, shopId);
  send(socket, CHANGED); // vừa nối (hay nối lại): tải lại để không sót việc lúc đứt
}

const leave = (socket) => sockets.delete(socket);

function publish(shopId) {
  for (const [socket, shop] of sockets) if (shop === shopId) send(socket, CHANGED);
}

// Đặt trước các route: việc ghi nào của quầy hay của khách đặt online mà thành công thì báo quầy.
function notifyAfterWrite(req, res, next) {
  const writes = req.method !== 'GET' && /^\/(pos\/|shop\/(orders|table\/))/.test(req.path) && !/\/(quote|lookup)$/.test(req.path);
  if (writes) res.on('finish', () => { if (res.statusCode < 400) publish(req.shop.shopId); });
  next();
}

module.exports = { join, leave, publish, notifyAfterWrite };
