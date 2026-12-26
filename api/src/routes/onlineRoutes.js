// /shop/*: khách đặt món, không cần đăng nhập. /pos/online-orders/*: quán xử lý đơn online.
const express = require('express');
const { staffOnly } = require('./identity');
const online = require('../services/onlineService');
const { parseItems } = require('./posRoutes');
const { fail, object, text, optionalText, money } = require('./posInput');

const router = express.Router();

function phone(value) {
  const digits = typeof value === 'string' ? value.replace(/[\s.]/g, '') : '';
  if (!/^0\d{9}$/.test(digits)) fail('phone', 'Số điện thoại gồm 10 số, bắt đầu bằng 0.');
  return digits;
}

// Đơn online giới hạn chặt hơn đơn tại quầy.
function items(list) {
  const parsed = parseItems(list);
  if (parsed.length > 20 || parsed.some((i) => i.quantity > 30)) fail('items', 'Đơn lớn quá, gọi quán để đặt nhé.');
  return parsed;
}

router.get('/shop/menu', async (req, res) => res.json({ data: await online.shopMenu() }));

router.post('/shop/quote', async (req, res) => {
  online.limit('lookup', req.ip);
  const b = object(req.body, ['items', 'discount_code', 'delivery'], 'body');
  if (b.delivery !== undefined && typeof b.delivery !== 'boolean') fail('delivery', 'delivery phải là true hoặc false.');
  res.json({
    data: await online.quote({
      items: items(b.items), discountCode: optionalText(b.discount_code, 'discount_code'), delivery: b.delivery === true,
    }),
  });
});

router.post('/shop/orders', async (req, res) => {
  online.limit('order', req.ip);
  const b = object(req.body, ['request_id', 'items', 'customer_name', 'phone', 'pickup_time', 'note', 'discount_code',
    'delivery_address', 'expected_total'], 'body');
  if (typeof b.pickup_time !== 'string' || !/^([01]\d|2[0-3]):[0-5]\d$/.test(b.pickup_time)) fail('pickup_time', 'Chọn giờ lấy.');
  const { order, created } = await online.place({
    // Tiền tố 'web:' để mã của khách không bao giờ trùng mã đơn tại quầy.
    requestId: `web:${text(b.request_id, 'request_id', 100)}`,
    items: items(b.items),
    customerName: text(b.customer_name, 'customer_name', 60),
    phone: phone(b.phone),
    pickupTime: b.pickup_time,
    note: optionalText(b.note, 'note'),
    discountCode: optionalText(b.discount_code, 'discount_code'),
    // Có địa chỉ là đơn giao tận nơi.
    address: b.delivery_address === undefined ? null : text(b.delivery_address, 'delivery_address', 300),
    expectedTotal: b.expected_total === undefined ? null : money(b.expected_total, 'expected_total'),
  });
  res.status(created ? 201 : 200).json({ data: order });
});

// POST để số điện thoại không nằm trên địa chỉ (log, lịch sử trình duyệt).
router.post('/shop/orders/lookup', async (req, res) => {
  online.limit('lookup', req.ip);
  const b = object(req.body, ['order_code', 'phone'], 'body');
  res.json({ data: await online.lookup(text(b.order_code, 'order_code', 30).toUpperCase(), phone(b.phone)) });
});

router.get('/pos/online-orders', ...staffOnly, async (req, res) => res.json({ data: await online.listOpen() }));

router.post('/pos/online-orders/:code/advance', ...staffOnly, async (req, res) => {
  const { progress } = object(req.body, ['progress'], 'body');
  if (!['preparing', 'ready', 'delivering'].includes(progress)) fail('progress', 'Bước là preparing, ready hoặc delivering.');
  res.json({ data: await online.advance(req.params.code, progress) });
});

router.post('/pos/online-orders/:code/collect', ...staffOnly, async (req, res) => {
  const { payment_method: method } = object(req.body, ['payment_method'], 'body');
  if (!['cash', 'vietqr'].includes(method)) fail('payment_method', 'Thanh toán là cash hoặc vietqr.');
  res.json({ data: await online.collect(req.user.id, req.params.code, method) });
});

router.post('/pos/online-orders/:code/cancel', ...staffOnly, async (req, res) => {
  const reason = text(object(req.body, ['reason'], 'body').reason, 'reason');
  res.json({ data: await online.cancel(req.user.id, req.params.code, reason) });
});

module.exports = router;
