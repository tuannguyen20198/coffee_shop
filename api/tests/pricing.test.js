// Tính tiền đơn — hàm thuần, không cần database.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const pricing = require('../src/services/pricing');

const products = [
  { id: 4, name: 'Cà phê muối', base_price: 35000, is_hidden: false },
  { id: 7, name: 'Trà vải', base_price: 35000, is_hidden: true },
  { id: 19, name: 'Bánh tiramisu', base_price: 35000, is_hidden: false },
];
const options = [
  { id: 26, product_id: 4, option_group: 'ice', name: 'Ít đá', price_delta: 0 },
  { id: 28, product_id: 4, option_group: 'size', name: 'M', price_delta: 0 },
  { id: 29, product_id: 4, option_group: 'size', name: 'L', price_delta: 10000 },
  { id: 31, product_id: 4, option_group: 'sugar', name: 'Ít đường', price_delta: 0 },
];
const code = (fn) => { try { fn(); } catch (e) { return [e.code, e.details]; } return null; };

test('giá 1 ly = giá gốc + tiền cộng thêm; thành tiền = giá × số lượng', () => {
  const lines = pricing.priceLines(
    [{ product_id: 4, option_ids: [26, 29, 31], quantity: 2 }, { product_id: 19, option_ids: [], quantity: 1 }],
    products, options,
  );
  assert.equal(lines[0].unit_price, 45000);
  assert.equal(lines[0].line_total, 90000);
  assert.deepEqual(lines[0].options.map((o) => o.group), ['size', 'ice', 'sugar']);
  assert.equal(lines[1].line_total, 35000);
});

test('món ẩn hoặc không có → PRODUCT_UNAVAILABLE kèm đủ mã món', () => {
  assert.deepEqual(
    code(() => pricing.priceLines([{ product_id: 7, option_ids: [], quantity: 1 }, { product_id: 999, option_ids: [], quantity: 1 }], products, options)),
    ['PRODUCT_UNAVAILABLE', { product_ids: [7, 999] }],
  );
});

test('tùy chọn sai → OPTION_INVALID (không thuộc món, trùng nhóm, thiếu nhóm)', () => {
  const run = (ids) => code(() => pricing.priceLines([{ product_id: 4, option_ids: ids, quantity: 1 }], products, options));
  assert.equal(run([26, 28, 99])[1].reason, 'not_for_product');
  assert.equal(run([28, 29, 26, 31])[1].reason, 'duplicate_group');
  assert.equal(run([28, 26])[1].reason, 'missing_group');
  assert.equal(code(() => pricing.priceLines([{ product_id: 19, option_ids: [28], quantity: 1 }], products, options))[0], 'OPTION_INVALID');
});

const now = new Date('2026-12-18T10:00:00+07:00');
const voucher = {
  id: 1, code: 'GIAM20K', discount_type: 'amount', discount_value: 20000, max_discount: null, min_order_amount: 50000,
  starts_at: new Date('2026-12-01T00:00:00+07:00'), ends_at: new Date('2027-01-01T00:00:00+07:00'),
  max_uses: 100, max_uses_per_customer: 3, is_active: true,
};
const noUse = { total: 0, byCustomer: 0 };
const reason = (v, subtotal, usage = noUse) => code(() => pricing.voucherDiscount(v, subtotal, usage, now))?.[1].reason;

test('voucher: giảm đúng tiền, phần trăm có trần, không quá tạm tính', () => {
  assert.equal(pricing.voucherDiscount(voucher, 105000, noUse, now), 20000);
  const pct = { ...voucher, discount_type: 'percent', discount_value: 10, max_discount: 15000, min_order_amount: null };
  assert.equal(pricing.voucherDiscount(pct, 99000, noUse, now), 9900);
  assert.equal(pricing.voucherDiscount(pct, 500000, noUse, now), 15000);
  assert.equal(pricing.voucherDiscount({ ...voucher, min_order_amount: null }, 15000, noUse, now), 15000);
});

test('voucher: đủ 6 lý do từ chối', () => {
  assert.equal(reason(null, 100000), 'not_found');
  assert.equal(reason({ ...voucher, is_active: false }, 100000), 'inactive');
  assert.equal(reason({ ...voucher, ends_at: now }, 100000), 'expired');
  assert.equal(reason({ ...voucher, starts_at: new Date(now.getTime() + 1) }, 100000), 'expired');
  assert.equal(reason(voucher, 49999), 'min_order');
  assert.equal(reason(voucher, 100000, { total: 100, byCustomer: 0 }), 'used_up');
  assert.equal(reason(voucher, 100000, { total: 5, byCustomer: 3 }), 'per_customer_limit');
});

test('điểm: không đủ điểm, vượt số tiền còn phải trả, tính đúng tổng', () => {
  assert.equal(code(() => pricing.pointsDiscount(5, 4, 100000))[0], 'POINTS_NOT_ENOUGH');
  assert.equal(code(() => pricing.pointsDiscount(10, 50, 9500))[0], 'VALIDATION_FAILED');
  const sums = pricing.totals([{ line_total: 105000 }], { voucher, usage: noUse, pointsToUse: 4, balance: 4, now });
  assert.deepEqual(sums, { subtotal: 105000, voucher_discount: 20000, points_used: 4, points_discount: 4000, total: 81000 });
});

test('giờ lấy: phải sau bây giờ và trong 06:30 – 21:00 giờ Việt Nam', () => {
  const check = (iso) => code(() => pricing.checkPickupTime(new Date(iso), now, '06:30', '21:00'))?.[0] ?? 'OK';
  assert.equal(check('2026-12-18T10:30:00+07:00'), 'OK');
  assert.equal(check('2026-12-18T21:00:00+07:00'), 'OK');
  assert.equal(check('2026-12-18T21:01:00+07:00'), 'PICKUP_TIME_INVALID');
  assert.equal(check('2026-12-19T06:29:00+07:00'), 'PICKUP_TIME_INVALID');
  assert.equal(check('2026-12-18T09:59:00+07:00'), 'PICKUP_TIME_INVALID');
  assert.equal(check('2026-12-18T23:30:00Z'), 'OK'); // = 06:30 ngày 19 giờ Việt Nam
});
