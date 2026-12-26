// Bán tại quầy: tính tiền ở server (app không gửi giá), tạo đơn, hủy đơn, báo cáo.
const { AppError } = require('../errors');
const db = require('../repositories/db');
const repo = require('../repositories/posRepository');
const stock = require('../repositories/stockRepository');
const { toVnIso } = require('./time');
const activityRepo = require('../repositories/activityRepository');
const loyalty = require('./loyaltyService');

// Bán nợ là cho khách giữ tiền của quán: luôn ghi vào nhật ký.
const logDebt = (client, userId, { name }, orderCode, total) => activityRepo.add(client, userId, 'debt',
  `Bán nợ ${Number(total).toLocaleString('vi-VN')} đ cho ${name} (${orderCode})`);

// Đổi điểm là tặng đồ ăn: cũng ghi vào nhật ký.
const logReward = (client, userId, phone, orderCode) => activityRepo.add(client, userId, 'discount',
  `Đổi ${loyalty.NEEDED} điểm tặng một phần cho ${phone} (${orderCode})`);

// Hàm thuần: tính từng dòng từ giá trong database.
function priceLines(items, products, toppings) {
  const productById = new Map(products.map((p) => [Number(p.id), p]));
  const toppingById = new Map(toppings.map((t) => [Number(t.id), t]));
  return items.map((item) => {
    const product = productById.get(item.product_id);
    // Món ẩn hoặc đã báo hết hôm nay đều không bán; combo hết khi món bên trong hết.
    if (!product || product.is_hidden || product.sold_out) {
      throw new AppError(409, 'PRODUCT_UNAVAILABLE', 'Có món đã hết, bỏ món đó khỏi giỏ nhé.', {
        product_ids: [item.product_id],
      });
    }
    const parts = product.combo_items ?? [];
    const points = (product.earns_point ? 1 : 0)
      + parts.reduce((sum, p) => sum + (productById.get(p.product_id)?.earns_point ? p.quantity : 0), 0);
    const chosen = item.toppings.map(({ id, quantity }) => {
      const t = toppingById.get(id);
      if (!t || t.is_hidden) throw new AppError(400, 'TOPPING_INVALID', 'Có topping không còn bán.', { topping_ids: [id] });
      return { id, name: t.name, price: t.price, quantity };
    });
    const unit_price = product.price + chosen.reduce((sum, t) => sum + t.price * t.quantity, 0);
    return {
      product_id: item.product_id, product_name: product.name, toppings: chosen, note: item.note,
      unit_price, quantity: item.quantity, line_total: unit_price * item.quantity, parts, points,
    };
  });
}

// Hàm thuần: không cho đặt quá số suất còn lại (cộng mọi dòng cùng món).
function checkRemaining(items, products) {
  for (const p of products) {
    if (p.remaining === null || p.remaining === undefined) continue;
    const wanted = items.filter((i) => i.product_id === Number(p.id)).reduce((sum, i) => sum + i.quantity, 0);
    if (wanted > p.remaining) {
      const left = p.remaining === 0 ? 'đã hết suất hôm nay' : `chỉ còn ${p.remaining} suất`;
      throw new AppError(409, 'PRODUCT_UNAVAILABLE', `${p.name} ${left}.`, { product_ids: [Number(p.id)] });
    }
  }
}

// Hàm thuần: số tiền được giảm. Mã không dùng được thì báo rõ vì sao.
function discountAmount(d, lines, subtotal) {
  const reject = (reason, message) => {
    throw new AppError(409, 'DISCOUNT_INVALID', message, { reason });
  };
  if (!d || !d.is_active) reject('not_found', 'Mã giảm giá không có hoặc đã tắt.');
  if (d.today < d.starts_on || d.today > d.ends_on) reject('expired', 'Mã không áp dụng cho hôm nay.');
  if (d.from_time && (d.now_time < d.from_time || d.now_time >= d.to_time)) {
    reject('time', `Mã chỉ áp dụng từ ${d.from_time} đến ${d.to_time}.`);
  }
  if (d.max_uses !== null && d.used >= d.max_uses) reject('used_up', 'Mã đã hết lượt dùng.');
  if (subtotal < d.min_total) reject('min_total', `Hóa đơn cần từ ${d.min_total}đ mới dùng được mã.`);
  const matching = d.product_id === null ? lines : lines.filter((l) => l.product_id === Number(d.product_id));
  const base = matching.reduce((sum, l) => sum + l.line_total, 0);
  if (base === 0) reject('product', 'Giỏ chưa có món được giảm.');
  if (d.discount_type === 'percent') return Math.floor((base * d.discount_value) / 100);
  return Math.min(d.discount_value, base);
}

// Tính cả giỏ từ giá trong database.
async function price(client, input) {
  const products = await repo.findProducts(client, input.items.map((i) => i.product_id));
  const toppings = await repo.findToppings(client, input.items.flatMap((i) => i.toppings.map((t) => t.id)));
  const lines = priceLines(input.items, products, toppings);
  // Món bên trong combo cũng tính vào số suất của món đó.
  checkRemaining([...lines, ...lines.flatMap((l) => l.parts.map((p) => ({ product_id: p.product_id, quantity: p.quantity * l.quantity })))], products);
  const subtotal = lines.reduce((sum, l) => sum + l.line_total, 0);
  let discount = 0;
  let discountCode = null;
  if (input.discountCode) {
    const found = await repo.findDiscount(client, input.discountCode);
    discount = discountAmount(found, lines, subtotal);
    discountCode = found.code;
  }
  // Đổi điểm: giảm thêm giá một phần, ghi chung vào ô giảm giá của đơn.
  let pointsUsed = 0;
  if (input.redeem) {
    discount += await loyalty.reward(client, { phone: input.debtor?.phone ?? input.phone, lines, remaining: subtotal - discount });
    pointsUsed = loyalty.NEEDED;
  }
  return { lines, subtotal, discount, discountCode, pointsUsed, total: subtotal - discount };
}

async function quote(input) {
  const { subtotal, discount, discountCode, total } = await price(db, input);
  return { subtotal, discount, discount_code: discountCode, total };
}

const format = ({ request_id, ...order }) => ({
  ...order,
  pickup_at: order.pickup_at && toVnIso(order.pickup_at),
  change: order.cash_received === null ? null : order.cash_received - order.total,
  created_at: toVnIso(order.created_at),
});

async function createOrder(userId, input) {
  return db.withTransaction(async (client) => {
    await repo.lockOrderCodes(client);
    // Bấm lại cùng request_id (mạng chậm) → trả đúng đơn cũ, không tạo đơn thứ hai.
    const existing = await repo.findByRequestId(input.requestId, client);
    if (existing) return { order: format(existing), created: false };

    // Khóa ở trên cũng giữ cho mã có giới hạn lượt không bị dùng quá.
    const { lines, discount, discountCode, pointsUsed, total } = await price(client, input);
    if (input.paymentMethod === 'vietqr') {
      // Giá hoặc mã giảm giá đổi sau khi khách đã xem số tiền → không ghi đơn sai số.
      if (input.transferAmount !== total) {
        throw new AppError(409, 'TOTAL_CHANGED', 'Số tiền phải thu đã đổi. Kiểm lại với khách rồi bấm Chuyển khoản lần nữa.', { total });
      }
    } else if (input.paymentMethod === 'cash' && input.cashReceived < total) {
      throw new AppError(400, 'CASH_NOT_ENOUGH', 'Tiền khách đưa chưa đủ.', { total });
    }
    const orderCode = await repo.nextOrderCode(client);
    await repo.insertOrder(client, { ...input, orderCode, userId, total, discount, discountCode, pointsUsed }, lines);
    await stock.consume(client, orderCode, userId, lines);
    if (input.debtor) await logDebt(client, userId, input.debtor, orderCode, total);
    if (pointsUsed) await logReward(client, userId, input.debtor?.phone ?? input.phone, orderCode);
    return { order: format(await repo.findByCode(orderCode, client)), created: true };
  });
}

async function listOrders(day) {
  return (await repo.listByDay(day)).map(format);
}

const searchOrders = async (text) => (await repo.search(text)).map(format);

async function cancelOrder(userId, code, reason) {
  const changed = await db.withTransaction(async (client) => {
    const done = await repo.cancel(code, userId, reason, client);
    if (done) await stock.restore(client, code, userId);
    return done;
  });
  const order = await repo.findByCode(code);
  if (!order) throw new AppError(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn.');
  if (!changed && order.status !== 'cancelled') throw new AppError(409, 'ORDER_NOT_CANCELLABLE', 'Đơn này không hủy được.');
  return format(order);
}

async function dayReport(day, period) {
  const { summary, by_hour, last_7_days, dishes, toppings } = await repo.report(day, period);
  return {
    day,
    period,
    ...summary,
    average_order: summary.orders ? Math.round(summary.revenue / summary.orders) : 0,
    items_sold: dishes.reduce((sum, d) => sum + d.quantity, 0),
    yesterday_revenue: last_7_days[5].revenue,
    by_hour, last_7_days, dishes, toppings,
  };
}

module.exports = { logDebt, logReward, price, format, priceLines, discountAmount, quote, createOrder, listOrders, searchOrders, cancelOrder, dayReport };
