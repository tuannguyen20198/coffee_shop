// Việc 7 — GET /api/v1/menu: ai cũng xem được, không cần đăng nhập, không nhận dữ liệu gửi lên.
const express = require('express');
const menuService = require('../services/menuService');

const router = express.Router();

router.get('/menu', async (req, res) => {
  res.json({ data: await menuService.getMenu() });
});

module.exports = router;
