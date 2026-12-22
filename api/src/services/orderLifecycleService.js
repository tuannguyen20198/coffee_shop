// Các việc còn lại về đơn: lịch sử (10), xem một đơn (11), hủy (12), giao ở quầy (14), đang pha / xong (22).
// Đổi trạng thái chạy trong giao dịch và khóa dòng đơn trước khi xem trạng thái hiện tại.
const { AppError } = require('../errors');
const db = require('../repositories/db');
const orderRepository = require('../repositories/orderRepository');
const pointRepository = require('../repositories/pointRepository');
const userRepository = require('../repositories/userRepository');
const { formatOrder, paymentStatus, publicOptions } = require('./orderService');
const { toVnIso } = require('./time');
const liveHub = require('./liveHub');
const pushService = require('./pushService');

const STATUS_NAMES = { placed: 'đã đặt', preparing: 'đang pha', ready: 'xong', picked_up: 'đã nhận', cancelled: 'đã hủy' };

const orderNotFound = () => new AppError(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn này.');
const paymentPending = () =>
  new AppError(409, 'PAYMENT_PENDING', 'Đơn chưa chuyển khoản xong, chưa pha hay giao được.');
const isUnpaidVietqr = (order) => order.payment_method === 'vietqr' && !order.paid_at;

// Khách chỉ thấy đơn của mình; đơn người khác cũng trả 404 để không ai dò được mã đơn.
// Nhân viên, chủ quán thấy mọi đơn (docs/api.md việc 11).
function canSee(user, order) {
  return user.role !== 'customer' || order.user_id === user.id;
}

// Hàm thuần: trạng thái đơn được đổi sang `to` (preparing / ready) không. Gửi lại đúng trạng thái đang có → không đổi gì.
// Trả 'same' | 'ok'; sai thì ném lỗi.
function checkTransition(order, to) {
  if (order.status === to) return 'same';
  if (order.status === 'placed' && to === 'preparing') {
    if (isUnpaidVietqr(order)) throw paymentPending();
    return 'ok';
  }
  if (order.status === 'preparing' && to === 'ready') return 'ok';
  throw new AppError(
    409,
    'STATUS_TRANSITION_INVALID',
    `Đơn đang "${STATUS_NAMES[order.status]}", không chuyển sang "${STATUS_NAMES[to]}" được.`,
    { from: order.status, to },
  );
}

// Hàm thuần: luật hủy của khách. Trả 'same' (đã hủy rồi) | 'ok'; sai thì ném lỗi.
function checkCancellable(order) {
  if (order.status === 'cancelled') return 'same';
  if (order.status === 'placed') return 'ok';
  if (order.status === 'preparing' || order.status === 'ready') {
    throw new AppError(409, 'ORDER_ALREADY_PREPARING', 'Quán đã bắt đầu pha, không hủy được nữa.');
  }
  throw new AppError(409, 'ORDER_NOT_CANCELLABLE', 'Đơn đã nhận rồi, không hủy được.');
}

// Hàm thuần: thông tin trang trả kèm danh sách.
function pageMeta(page, perPage, total) {
  return { page, per_page: perPage, total, has_next: page * perPage < total };
}

// Việc 10. filter: { statuses, page, perPage } từ parseOrderListQuery.
// Trả { orders, meta }; trang quá cuối thì orders rỗng, không báo lỗi.
async function listOrders(userId, { statuses = null, page = 1, perPage = 20 } = {}) {
  const [total, rows] = await Promise.all([
    orderRepository.countByUser(userId, { statuses }),
    orderRepository.listByUser(userId, { statuses, limit: perPage, offset: (page - 1) * perPage }),
  ]);
  return { orders: rows.map(formatListItem), meta: pageMeta(page, perPage, total) };
}

function formatListItem(o) {
  return {
    order_code: o.order_code,
    status: o.status,
    payment_status: o.payment_method === 'cash' ? 'not_required' : o.paid_at ? 'paid' : 'unpaid',
    pickup_at: toVnIso(o.pickup_at),
    total: o.total,
    item_count: o.item_count,
    created_at: toVnIso(o.created_at),
  };
}

// Việc 24: đơn của quán chưa giao (nhân viên, chủ quán — kiểm ở routes). Trả đủ một lần, chưa chia trang.
async function listShopOrders() {
  const rows = await orderRepository.listOpenForShop();
  return rows.map((o) => ({
    order_code: o.order_code,
    status: o.status,
    payment_method: o.payment_method,
    payment_status: paymentStatus(o),
    pickup_at: toVnIso(o.pickup_at),
    items: o.items.map((i) => ({ product_name: i.product_name, options: publicOptions(i.options), quantity: i.quantity })),
    note: o.note,
    created_at: toVnIso(o.created_at),
  }));
}

// Việc 11.
async function getOrder(user, orderCode) {
  const order = await orderRepository.findByCode(orderCode);
  if (!order || !canSee(user, order)) throw orderNotFound();
  return formatOrder(order);
}

// Việc 12: chỉ khách chủ đơn hủy được; hủy lại vẫn trả đơn đã hủy.
async function cancelOrder(user, orderCode) {
  return publishIfChanged(await db.withTransaction(async (client) => {
    // Khóa khách trước rồi mới khóa đơn, cùng thứ tự với lúc đặt đơn, để không bị kẹt chéo khi trả điểm.
    await userRepository.lockById(client, user.id);
    const order = await orderRepository.findByCode(orderCode, { client, forUpdate: true });
    if (!order || order.user_id !== user.id) throw orderNotFound();
    if (checkCancellable(order) === 'same') return { order: formatOrder(order), changed: false };

    await orderRepository.markCancelled(client, order.id, 'customer');
    // Trả lại điểm khách đã dùng cho đơn này (docs/erd.md: reason 'refund' = trả lại khi hủy).
    if (order.points_used > 0) {
      const balance = await pointRepository.getBalance(user.id, client);
      await pointRepository.insert(client, {
        userId: user.id,
        orderId: order.id,
        pointsChange: order.points_used,
        balanceAfter: balance + order.points_used,
        reason: 'refund',
      });
    }
    return { order: formatOrder(await orderRepository.findById(order.id, client)), changed: true };
  }));
}

// Việc 14: giao ở quầy (nhân viên, chủ quán — kiểm ở routes). Chỉ ghi một lần; bấm lại trả already_picked_up: true.
async function pickupOrder(user, orderCode) {
  return publishIfChanged(await db.withTransaction(async (client) => {
    const order = await orderRepository.findByCode(orderCode, { client, forUpdate: true });
    if (!order) throw orderNotFound();
    if (order.status === 'picked_up') return { order: { ...formatOrder(order), already_picked_up: true }, changed: false };
    if (order.status === 'cancelled') throw new AppError(409, 'ORDER_CANCELLED', 'Đơn này đã hủy, không giao được.');
    if (isUnpaidVietqr(order)) throw paymentPending();

    await orderRepository.markPickedUp(client, order.id, user.id);
    // [ĐOÁN] Cộng điểm khi khách nhận món: chưa làm, chờ chủ quán chốt.
    const picked = await orderRepository.findById(order.id, client);
    return { order: { ...formatOrder(picked), already_picked_up: false }, changed: true };
  }));
}

// Việc 22: placed → preparing → ready (nhân viên, chủ quán — kiểm ở routes).
async function changeStatus(user, orderCode, to) {
  return publishIfChanged(await db.withTransaction(async (client) => {
    const order = await orderRepository.findByCode(orderCode, { client, forUpdate: true });
    if (!order) throw orderNotFound();
    if (checkTransition(order, to) === 'same') return { order: formatOrder(order), changed: false };
    await orderRepository.setStatus(client, order.id, to);
    return { order: formatOrder(await orderRepository.findById(order.id, client)), changed: true, ownerId: order.user_id };
  }));
}

// Giao dịch đã ghi xong mới báo tin cho chủ đơn (docs/api.md mục "Báo tin trực tiếp"); bấm lại không đổi gì thì không báo.
function publishIfChanged({ order, changed, ownerId }) {
  if (changed) liveHub.publishOrderStatus(order);
  // Vừa chuyển sang "sẵn sàng" → thông báo đẩy tới các điện thoại của chủ đơn (chạy nền, docs/api.md "Thông báo đẩy").
  if (changed && order.status === 'ready' && ownerId) pushService.notifyOrderReady({ userId: ownerId, orderCode: order.order_code });
  return order;
}

module.exports = {
  listOrders, listShopOrders, pageMeta, getOrder, cancelOrder, pickupOrder, changeStatus, checkTransition, checkCancellable, orderNotFound,
};
