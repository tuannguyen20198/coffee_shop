// Việc 7 — GET /api/v1/menu, việc 23 — GET /api/v1/menu/products/{id}: ai cũng xem được, không cần đăng nhập.
// Lọc và sắp xếp qua đường dẫn: ?category_id=2&q=trà&sort=price (xem "Lọc và sắp xếp" trong docs/api.md).
const express = require('express');
const menuService = require('../services/menuService');
const { parseMenuQuery } = require('./listQuery');

const router = express.Router();

router.get('/menu', async (req, res) => {
  const query = parseMenuQuery(req.query);
  res.json({ data: await menuService.getMenu(query) });
});

// Việc 23 — GET /api/v1/menu/products/{id}: một món, kể cả món tạm hết (is_available: false).
// Mã món sai dạng (abc, 0, 1.5, số quá lớn) cũng trả 404 như món không có.
const PRODUCT_ID_PATTERN = /^[1-9]\d{0,14}$/;
router.get('/menu/products/:id', async (req, res) => {
  if (!PRODUCT_ID_PATTERN.test(req.params.id)) throw menuService.productNotFound();
  res.json({ data: await menuService.getProduct(Number(req.params.id)) });
});

module.exports = router;
