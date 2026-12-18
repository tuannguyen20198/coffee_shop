// Tính tiền đơn — hàm thuần, không đọc database, để test riêng được.
// Giá luôn lấy từ thực đơn hiện tại; app không gửi giá (CLAUDE.md §7, docs/api.md).
const { AppError, validationFailed } = require('../errors');

// [ĐOÁN, chờ chủ quán chốt] 1 điểm = 1.000đ (giống dữ liệu mẫu, docs/erd.md).
const POINT_VALUE = 1000;
const GROUP_ORDER = ['size', 'ice', 'sugar'];

const formatMoney = (n) => `${n.toLocaleString('vi-VN')}đ`;

// Ghép dòng món: kiểm món còn bán, tùy chọn thuộc món và đủ mỗi nhóm đúng một; tính giá 1 ly và thành tiền.
// products: các dòng { id, name, base_price, is_hidden } của món được gọi; options: tùy chọn đang bật của các món đó.
function priceLines(items, products, options) {
  const productById = new Map(products.map((p) => [p.id, p]));
  const unavailable = [
    ...new Set(items.map((i) => i.product_id).filter((id) => !productById.has(id) || productById.get(id).is_hidden)),
  ];
  if (unavailable.length > 0) {
    throw new AppError(409, 'PRODUCT_UNAVAILABLE', 'Có món trong giỏ đã hết, bạn bỏ ra rồi đặt lại nhé.', {
      product_ids: unavailable,
    });
  }

  return items.map((item) => {
    const product = productById.get(item.product_id);
    const own = options.filter((o) => o.product_id === product.id);
    const groups = new Set(own.map((o) => o.option_group));
    const chosen = [];
    const invalid = (reason) =>
      new AppError(400, 'OPTION_INVALID', `Tùy chọn của món "${product.name}" chưa đúng, bạn chọn lại nhé.`, {
        product_id: product.id,
        reason,
      });

    for (const id of item.option_ids) {
      const option = own.find((o) => o.id === id);
      if (!option) throw invalid('not_for_product'); // không thuộc món này hoặc đang tạm hết
      if (chosen.some((c) => c.option_group === option.option_group)) throw invalid('duplicate_group');
      chosen.push(option);
    }
    if (chosen.length !== groups.size) throw invalid('missing_group'); // mỗi nhóm chọn đúng một

    chosen.sort((a, b) => GROUP_ORDER.indexOf(a.option_group) - GROUP_ORDER.indexOf(b.option_group));
    const unitPrice = product.base_price + chosen.reduce((sum, o) => sum + o.price_delta, 0);
    return {
      product_id: product.id,
      product_name: product.name,
      base_price: product.base_price,
      options: chosen.map((o) => ({ option_id: o.id, group: o.option_group, name: o.name, price_delta: o.price_delta })),
      unit_price: unitPrice,
      quantity: item.quantity,
      line_total: unitPrice * item.quantity,
    };
  });
}

function voucherInvalid(reason, message, extra) {
  return new AppError(409, 'VOUCHER_INVALID', message, { reason, ...extra });
}

// Tiền voucher giảm. usage: { total, byCustomer } = số đơn chưa hủy đã dùng voucher này.
// [ĐOÁN] đơn đã hủy không tính lượt (docs/erd.md); giảm không quá tạm tính.
function voucherDiscount(voucher, subtotal, usage, now) {
  if (!voucher) throw voucherInvalid('not_found', 'Không có mã giảm giá này.');
  if (!voucher.is_active) throw voucherInvalid('inactive', 'Mã giảm giá này đã ngừng dùng.');
  if (now < voucher.starts_at || now >= voucher.ends_at) {
    throw voucherInvalid('expired', 'Mã giảm giá đã hết hạn hoặc chưa tới ngày dùng.');
  }
  if (voucher.min_order_amount !== null && subtotal < voucher.min_order_amount) {
    throw voucherInvalid('min_order', `Đơn từ ${formatMoney(voucher.min_order_amount)} mới dùng được mã này.`, {
      min_order_amount: voucher.min_order_amount,
    });
  }
  if (voucher.max_uses !== null && usage.total >= voucher.max_uses) {
    throw voucherInvalid('used_up', 'Mã giảm giá đã hết lượt.');
  }
  if (voucher.max_uses_per_customer !== null && usage.byCustomer >= voucher.max_uses_per_customer) {
    throw voucherInvalid('per_customer_limit', 'Bạn đã dùng hết lượt của mã này.');
  }
  let discount =
    voucher.discount_type === 'amount'
      ? voucher.discount_value
      : Math.floor((subtotal * voucher.discount_value) / 100);
  if (voucher.max_discount !== null) discount = Math.min(discount, voucher.max_discount);
  return Math.min(discount, subtotal);
}

// Tiền giảm nhờ điểm. [ĐOÁN] dùng chung được với voucher; không giảm quá số tiền còn phải trả.
function pointsDiscount(pointsToUse, balance, amountLeft) {
  if (pointsToUse === 0) return 0;
  if (pointsToUse > balance) {
    throw new AppError(409, 'POINTS_NOT_ENOUGH', `Bạn chỉ còn ${balance} điểm.`, { balance });
  }
  const maxPoints = Math.floor(amountLeft / POINT_VALUE);
  if (pointsToUse > maxPoints) {
    throw validationFailed({ points_to_use: `Đơn này dùng tối đa ${maxPoints} điểm.` });
  }
  return pointsToUse * POINT_VALUE;
}

// Cộng tất cả: tạm tính → trừ voucher → trừ điểm → tổng.
function totals(lines, { voucher, usage, pointsToUse, balance, now }) {
  const subtotal = lines.reduce((sum, l) => sum + l.line_total, 0);
  const vDiscount = voucher === undefined ? 0 : voucherDiscount(voucher, subtotal, usage, now);
  const pDiscount = pointsDiscount(pointsToUse, balance, subtotal - vDiscount);
  return {
    subtotal,
    voucher_discount: vDiscount,
    points_used: pointsToUse,
    points_discount: pDiscount,
    total: subtotal - vDiscount - pDiscount,
  };
}

// Phút trong ngày theo giờ Việt Nam (UTC+7, không đổi giờ theo mùa).
function vnMinutesOfDay(date) {
  const vn = new Date(date.getTime() + 7 * 3600_000);
  return vn.getUTCHours() * 60 + vn.getUTCMinutes();
}
const toMinutes = (hhmm) => Number(hhmm.slice(0, 2)) * 60 + Number(hhmm.slice(3, 5));

// Giờ lấy phải sau bây giờ và trong giờ mở cửa (tính cả đúng giờ đóng cửa).
// Giờ lấy sớm nhất sau mấy phút, có cho hẹn sang hôm sau không: cần hỏi chủ quán — tạm chưa chặn.
function checkPickupTime(pickupAt, now, openTime, closeTime) {
  const minutes = vnMinutesOfDay(pickupAt);
  if (pickupAt <= now || minutes < toMinutes(openTime) || minutes > toMinutes(closeTime)) {
    throw new AppError(
      400,
      'PICKUP_TIME_INVALID',
      `Giờ lấy phải sau bây giờ và trong giờ mở cửa ${openTime} – ${closeTime}.`,
      { open_time: openTime, close_time: closeTime },
    );
  }
}

module.exports = { priceLines, voucherDiscount, pointsDiscount, totals, checkPickupTime, POINT_VALUE };
