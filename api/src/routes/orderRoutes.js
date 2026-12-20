// Việc 8–12, 14, 22, 24 về đơn. Ở đây chỉ nhận và kiểm; tính toán ở services/.
const express = require('express');
const { requireUser, customerOnly, staffOnly } = require('./identity');
const {
  parseQuoteInput, parseOrderInput, isOrderCode, parseEmptyBody, parseStatusInput,
} = require('./orderValidation');
const { parseOrderListQuery } = require('./listQuery');
const { AppError } = require('../errors');
const orderService = require('../services/orderService');
const lifecycle = require('../services/orderLifecycleService');

const router = express.Router();

// POST /api/v1/orders/quote — chỉ để xem, không tạo đơn.
router.post('/orders/quote', ...customerOnly, async (req, res) => {
  const input = parseQuoteInput(req.body);
  res.json({ data: await orderService.quote(req.user.id, input) });
});

// POST /api/v1/orders — mới tạo: 201; mã yêu cầu đã có, cùng giỏ: 200 kèm đúng đơn cũ.
router.post('/orders', ...customerOnly, async (req, res) => {
  const input = parseOrderInput(req.body, req.headers);
  const { order, created } = await orderService.createOrder(req.user.id, input);
  res.status(created ? 201 : 200).json({ data: order });
});

// Mã đơn sai dạng → 404 như đơn không có.
router.param('orderCode', (req, res, next, value) => {
  next(isOrderCode(value) ? undefined : lifecycle.orderNotFound());
});

// GET /api/v1/orders?status=&sort=-created_at&page=&per_page= — lịch sử đơn của chính mình, mới nhất trước.
// `data` vẫn là danh sách đơn như trước; thông tin trang nằm ở `meta` bên cạnh.
router.get('/orders', ...customerOnly, async (req, res) => {
  const filter = parseOrderListQuery(req.query);
  const { orders, meta } = await lifecycle.listOrders(req.user.id, filter);
  res.json({ data: orders, meta });
});

// GET /api/v1/staff/orders — đơn quán chưa giao (việc 24), nhân viên và chủ quán. Không nhận ô lọc nào.
router.get('/staff/orders', ...staffOnly, async (req, res) => {
  const unknown = Object.keys(req.query);
  if (unknown.length) {
    throw new AppError(400, 'VALIDATION_FAILED', 'Danh sách đơn của quán chưa lọc hay sắp xếp được.', {
      fields: Object.fromEntries(unknown.map((k) => [k, `Không nhận ô "${k}".`])),
    });
  }
  res.json({ data: await lifecycle.listShopOrders() });
});

// GET /api/v1/orders/{order_code}
router.get('/orders/:orderCode', requireUser, async (req, res) => {
  res.json({ data: await lifecycle.getOrder(req.user, req.params.orderCode) });
});

// POST /api/v1/orders/{order_code}/cancel
router.post('/orders/:orderCode/cancel', ...customerOnly, async (req, res) => {
  parseEmptyBody(req.body);
  res.json({ data: await lifecycle.cancelOrder(req.user, req.params.orderCode) });
});

// POST /api/v1/orders/{order_code}/pickup
router.post('/orders/:orderCode/pickup', ...staffOnly, async (req, res) => {
  parseEmptyBody(req.body);
  res.json({ data: await lifecycle.pickupOrder(req.user, req.params.orderCode) });
});

// POST /api/v1/orders/{order_code}/status
router.post('/orders/:orderCode/status', ...staffOnly, async (req, res) => {
  const status = parseStatusInput(req.body);
  res.json({ data: await lifecycle.changeStatus(req.user, req.params.orderCode, status) });
});

module.exports = router;
