// Việc 8–12, 14, 22 về đơn. Ở đây chỉ nhận và kiểm; tính toán ở services/.
const express = require('express');
const { requireUser, customerOnly, staffOnly } = require('./identity');
const {
  parseQuoteInput, parseOrderInput, isOrderCode, parseEmptyBody, parseStatusInput,
} = require('./orderValidation');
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

// GET /api/v1/orders — lịch sử đơn của chính mình, mới nhất trước, trả đủ một lần.
router.get('/orders', ...customerOnly, async (req, res) => {
  res.json({ data: await lifecycle.listOrders(req.user.id) });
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
