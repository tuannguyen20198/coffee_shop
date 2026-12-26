// Đơn online: đặt (không đăng nhập), tra cứu, quán xử lý và thu tiền. Tiền do server tính.
const { AppError } = require('../errors');
const db = require('../repositories/db');
const repo = require('../repositories/posRepository');
const online = require('../repositories/onlineRepository');
const settingsRepo = require('../repositories/settingsRepository');
const stock = require('../repositories/stockRepository');
const zones = require('../repositories/zoneRepository');
const posService = require('./posService');
const { createRateLimiter } = require('./rateLimiter');
const { acceptingOnline, pickupAllowed, pickupSlots, deliveryFee } = require('./settingsService');

const MAX_OPEN_PER_PHONE = 3;
// Theo IP, giữ trong bộ nhớ. Sau proxy mọi khách có thể chung một IP (xem docs/viec-con-lai.md).
const limiters = {
  order: createRateLimiter({ limit: 30, windowMs: 15 * 60_000 }),
  lookup: createRateLimiter({ limit: 200, windowMs: 15 * 60_000 }),
};
function limit(name, ip) {
  if (!limiters[name].hit(ip).allowed) {
    throw new AppError(429, 'TOO_MANY_REQUESTS', 'Bạn thao tác quá nhiều lần, đợi ít phút rồi thử lại.');
  }
}

async function shopMenu() {
  const settings = await settingsRepo.get();
  const { categories, products, toppings } = await repo.menu();
  const now = new Date();
  const slots = acceptingOnline(settings, now) ? pickupSlots(settings, now) : [];
  return {
    categories,
    // Khách không cần biết món nào được tích điểm.
    products: products.filter((p) => !p.is_hidden && !p.sold_out && p.remaining !== 0).map(({ earns_point, ...p }) => p),
    toppings: toppings.filter((t) => !t.is_hidden),
    open_time: settings.open_time,
    close_time: settings.close_time,
    accepting_online: slots.length > 0,
    pickup_slots: slots,
    delivery: {
      enabled: settings.delivery_enabled,
      fee: settings.delivery_fee,
      free_from: settings.free_delivery_from,
      zones: (await zones.active()).map(({ id, name, fee }) => ({ id, name, fee })),
    },
  };
}

// Tiền món cộng phí giao (nếu giao tận nơi). total là số khách phải trả.
// Còn khu đang dùng thì phải chọn một khu và trả phí của khu đó; không có khu nào thì phí đồng giá.
function addDelivery(settings, active, priced, delivery, zoneId) {
  if (delivery && !settings.delivery_enabled) {
    throw new AppError(409, 'DELIVERY_UNAVAILABLE', 'Quán đang không giao tận nơi. Chọn "Đến lấy" nhé.');
  }
  let zone = null;
  if (delivery && active.length > 0) {
    zone = active.find((z) => Number(z.id) === zoneId);
    if (!zone) throw new AppError(409, 'ZONE_REQUIRED', 'Chọn khu vực giao nhé.');
  }
  const fee = delivery ? deliveryFee({ ...settings, delivery_fee: zone ? zone.fee : settings.delivery_fee }, priced.total) : 0;
  return { ...priced, deliveryFee: fee, zoneName: zone?.name ?? null, total: priced.total + fee };
}

async function quote({ delivery, zoneId, ...input }) {
  const priced = addDelivery(await settingsRepo.get(), await zones.active(), await posService.price(db, input), delivery, zoneId);
  return {
    subtotal: priced.subtotal, discount: priced.discount, discount_code: priced.discountCode,
    delivery_fee: priced.deliveryFee, total: priced.total,
  };
}

// Chỉ trả những gì khách cần xem.
const forCustomer = (o) => ({
  order_code: o.order_code, status: o.status, progress: o.progress, total: o.total, discount: o.discount,
  customer_name: o.customer_name, note: o.note, cancel_reason: o.cancel_reason,
  delivery_address: o.delivery_address, delivery_fee: o.delivery_fee, delivery_zone: o.delivery_zone,
  pickup_at: o.pickup_at, created_at: o.created_at,
  items: o.items.map(({ product_name, toppings, note, quantity, line_total, parts }) => ({
    product_name, toppings, note, quantity, line_total, parts,
  })),
});

async function place(input) {
  return db.withTransaction(async (client) => {
    await repo.lockOrderCodes(client);
    const existing = await repo.findByRequestId(input.requestId, client);
    if (existing && existing.customer_phone === input.phone) {
      return { order: forCustomer(posService.format(existing)), created: false };
    }
    if (existing) throw new AppError(409, 'REQUEST_ID_USED', 'Đặt lại giỏ hàng rồi thử lại nhé.');

    const settings = await settingsRepo.get();
    const now = new Date();
    if (!acceptingOnline(settings, now)) throw new AppError(409, 'SHOP_CLOSED', 'Quán đang không nhận đơn online.');
    if (!pickupAllowed(settings, now, input.pickupTime)) {
      throw new AppError(409, 'PICKUP_TIME_INVALID', 'Giờ lấy không còn nhận được, chọn giờ khác nhé.');
    }
    if ((await online.countOpenByPhone(client, input.phone)) >= MAX_OPEN_PER_PHONE) {
      throw new AppError(409, 'TOO_MANY_OPEN_ORDERS', `Số này đang có ${MAX_OPEN_PER_PHONE} đơn chưa lấy. Gọi quán để đặt thêm nhé.`);
    }
    const priced = addDelivery(settings, await zones.active(client), await posService.price(client, input),
      input.address !== null, input.zoneId);
    const { lines, discount, discountCode, total } = priced;
    // Phí giao hoặc giá đổi sau khi khách đã xem tổng tiền: không ghi đơn sai số.
    if (input.expectedTotal !== null && input.expectedTotal !== total) {
      throw new AppError(409, 'TOTAL_CHANGED', 'Tổng tiền vừa đổi. Xem lại rồi bấm đặt lần nữa nhé.', { total });
    }
    const orderCode = await repo.nextOrderCode(client);
    await online.insert(client, { ...input, orderCode, total, discount, discountCode, deliveryFee: priced.deliveryFee, zoneName: priced.zoneName }, lines);
    return { order: forCustomer(posService.format(await repo.findByCode(orderCode, client))), created: true };
  });
}

// Cần đúng cả mã đơn lẫn số điện thoại; sai cái nào cũng trả cùng một câu.
async function lookup(code, phone) {
  const order = await repo.findByCode(code);
  if (!order || order.source !== 'online' || order.customer_phone !== phone) {
    throw new AppError(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn. Kiểm lại mã đơn và số điện thoại.');
  }
  return forCustomer(posService.format(order));
}

const listOpen = async () => (await repo.listOpenOnline()).map(posService.format);

// Đơn đã thu / đã hủy thì không đổi được nữa.
async function result(code, changed) {
  const order = await repo.findByCode(code);
  if (!order || order.source !== 'online') throw new AppError(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn.');
  if (!changed) throw new AppError(409, 'ORDER_NOT_OPEN', 'Đơn này đã xong hoặc đã hủy. Tải lại danh sách nhé.');
  return posService.format(order);
}

const advance = async (code, progress) => result(code, await online.advance(code, progress));

async function collect(userId, code, method) {
  const changed = await db.withTransaction(async (client) => {
    if (!(await online.collect(client, code, userId, method))) return false;
    const { items } = await repo.findByCode(code, client);
    await stock.consume(client, code, userId, items.map((i) => ({ ...i, product_id: Number(i.product_id) })));
    return true;
  });
  return result(code, changed);
}

// Nhân viên được từ chối đơn online chưa thu tiền (đơn ảo, khách không tới), bắt buộc ghi lý do.
async function cancel(userId, code, reason) {
  const order = await repo.findByCode(code);
  const open = order?.source === 'online' && order.status === 'pending';
  return result(code, open && (await repo.cancel(code, userId, reason)));
}

module.exports = { shopMenu, quote, place, lookup, listOpen, advance, collect, cancel, limit, limiters };
