// Tạm tính (việc 8) và đặt đơn (việc 9).
// Đặt đơn chạy trong MỘT giao dịch: ghi đủ orders + order_items + point_history, hoặc không ghi gì.
const config = require('../config');
const { AppError } = require('../errors');
const db = require('../repositories/db');
const menuRepository = require('../repositories/menuRepository');
const voucherRepository = require('../repositories/voucherRepository');
const pointRepository = require('../repositories/pointRepository');
const userRepository = require('../repositories/userRepository');
const orderRepository = require('../repositories/orderRepository');
const pricing = require('./pricing');
const { toVnIso } = require('./time');

// Đọc thực đơn, voucher, điểm rồi tính tiền. lock = true khi đặt đơn (khóa voucher tới hết giao dịch).
async function price(client, userId, input, now, { lock }) {
  const productIds = [...new Set(input.items.map((i) => i.product_id))];
  const products = await menuRepository.findProductsByIds(productIds, client);
  const options = await menuRepository.listVisibleOptions(productIds, client);
  const lines = pricing.priceLines(input.items, products, options);

  let voucher;
  let usage;
  if (input.voucherCode) {
    voucher = await voucherRepository.findByCode(input.voucherCode, { client, forUpdate: lock });
    if (voucher) usage = await voucherRepository.countUsage(voucher.id, userId, client);
  }
  const balance = input.pointsToUse > 0 ? await pointRepository.getBalance(userId, client) : 0;
  const sums = pricing.totals(lines, { voucher: input.voucherCode ? voucher : undefined, usage, pointsToUse: input.pointsToUse, balance, now });
  return { lines, voucher: voucher || null, balance, ...sums };
}

const publicOptions = (options) => options.map((o) => ({ group: o.group, name: o.name }));
const publicLine = (l) => ({
  product_id: l.product_id,
  product_name: l.product_name,
  options: publicOptions(l.options),
  unit_price: l.unit_price,
  quantity: l.quantity,
  line_total: l.line_total,
});

async function quote(userId, input, now = new Date()) {
  const p = await price(db, userId, input, now, { lock: false });
  return {
    items: p.lines.map(publicLine),
    subtotal: p.subtotal,
    voucher_code: p.voucher ? p.voucher.code : null,
    voucher_discount: p.voucher_discount,
    points_used: p.points_used,
    points_discount: p.points_discount,
    total: p.total,
  };
}

// payment_status suy ra, không lưu cột riêng (docs/api.md).
function paymentStatus(order) {
  if (order.payment_method === 'cash') return 'not_required';
  return order.paid_at ? 'paid' : 'unpaid';
}

// Đơn đầy đủ như việc 11.
function formatOrder(order) {
  return {
    order_code: order.order_code,
    status: order.status,
    payment_method: order.payment_method,
    payment_status: paymentStatus(order),
    payment_deadline: toVnIso(order.payment_deadline),
    paid_at: toVnIso(order.paid_at),
    // Tài khoản nhận tiền chưa chốt: tạm chỉ trả số tiền và nội dung chuyển khoản (= mã đơn).
    vietqr: order.payment_method === 'vietqr' ? { amount: order.total, transfer_content: order.order_code } : null,
    pickup_at: toVnIso(order.pickup_at),
    items: order.items.map(publicLine),
    subtotal: order.subtotal,
    voucher_code: order.voucher_code,
    voucher_discount: order.voucher_discount,
    points_used: order.points_used,
    points_discount: order.points_discount,
    total: order.total,
    note: order.note,
    cancel_reason: order.cancel_reason,
    picked_up_at: toVnIso(order.picked_up_at),
    created_at: toVnIso(order.created_at),
  };
}

// "Giỏ" của một lần đặt, để biết lần gửi lại có giống lần đầu không.
function cartFingerprint({ items, pickupAt, paymentMethod, voucherCode, pointsToUse, note }) {
  const lines = items
    .map((i) => `${i.product_id}:${[...i.option_ids].sort((a, b) => a - b).join(',')}x${i.quantity}`)
    .sort();
  return JSON.stringify([lines, pickupAt.getTime(), paymentMethod, voucherCode ? voucherCode.toUpperCase() : null, pointsToUse, note ?? null]);
}

function fingerprintOfOrder(order) {
  return cartFingerprint({
    items: order.items.map((i) => ({ product_id: i.product_id, option_ids: i.options.map((o) => o.option_id), quantity: i.quantity })),
    pickupAt: order.pickup_at,
    paymentMethod: order.payment_method,
    voucherCode: order.voucher_code,
    pointsToUse: order.points_used,
    note: order.note,
  });
}

// Mã yêu cầu đã có: cùng giỏ → trả đơn cũ (200); giỏ khác → REQUEST_ID_REUSED.
function replay(existing, input) {
  if (fingerprintOfOrder(existing) !== cartFingerprint(input)) {
    throw new AppError(409, 'REQUEST_ID_REUSED', 'Mã yêu cầu này đã dùng cho một giỏ khác, bạn bấm đặt lại nhé.');
  }
  return { order: formatOrder(existing), created: false };
}

async function createOrder(userId, input, now = new Date()) {
  try {
    return await db.withTransaction(async (client) => {
      if (!(await userRepository.lockById(client, userId))) {
        throw new AppError(401, 'UNAUTHENTICATED', 'Bạn cần đăng nhập lại.');
      }
      // Xem mã yêu cầu trước mọi kiểm tra khác: bấm lại sau khi giờ lấy đã qua vẫn nhận lại đúng đơn cũ.
      const existing = await orderRepository.findByRequestId(userId, input.requestId, client);
      if (existing) return replay(existing, input);

      pricing.checkPickupTime(input.pickupAt, now, config.openTime, config.closeTime);
      const p = await price(client, userId, input, now, { lock: true });

      const orderId = await orderRepository.insertOrder(client, {
        orderCode: await orderRepository.nextOrderCode(client),
        userId,
        requestId: input.requestId,
        pickupAt: input.pickupAt,
        paymentMethod: input.paymentMethod,
        voucherId: p.voucher ? p.voucher.id : null,
        voucherCode: p.voucher ? p.voucher.code : null,
        subtotal: p.subtotal,
        voucherDiscount: p.voucher_discount,
        pointsUsed: p.points_used,
        pointsDiscount: p.points_discount,
        total: p.total,
        note: input.note,
      });
      await orderRepository.insertItems(client, orderId, p.lines);
      if (p.points_used > 0) {
        await pointRepository.insert(client, {
          userId,
          orderId,
          pointsChange: -p.points_used,
          balanceAfter: p.balance - p.points_used,
          reason: 'spend',
        });
      }
      // [ĐOÁN] Cộng điểm khi mua: chưa làm, chờ chủ quán chốt cộng lúc đặt hay lúc nhận món.
      return { order: formatOrder(await orderRepository.findById(orderId, client)), created: true };
    });
  } catch (err) {
    // Phòng hờ hai lần gửi cùng mã lọt qua cùng lúc: luật UNIQUE (user_id, request_id) chặn lần sau.
    if (err.code === '23505' && err.constraint === 'orders_request_id_key') {
      const existing = await orderRepository.findByRequestId(userId, input.requestId);
      if (existing) return replay(existing, input);
    }
    throw err;
  }
}

module.exports = { quote, createOrder, formatOrder, paymentStatus, publicOptions };
