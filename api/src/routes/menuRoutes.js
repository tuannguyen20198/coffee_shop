// Việc 7 — GET /api/v1/menu: ai cũng xem được, không cần đăng nhập.
// Lọc và sắp xếp qua đường dẫn: ?category_id=2&q=trà&sort=price (xem "Lọc và sắp xếp" trong docs/api.md).
const express = require('express');
const menuService = require('../services/menuService');
const { parseMenuQuery } = require('./listQuery');

const router = express.Router();

router.get('/menu', async (req, res) => {
  const query = parseMenuQuery(req.query);
  res.json({ data: await menuService.getMenu(query) });
});

module.exports = router;
