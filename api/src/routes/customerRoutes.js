// Danh sách khách hàng (chỉ chủ quán: có số điện thoại và tiền mua của khách).
const express = require('express');
const { requireUser, requireRole } = require('./identity');
const repo = require('../repositories/customerRepository');
const loyalty = require('../repositories/loyaltyRepository');
const { fail, text } = require('./posInput');

const router = express.Router();

router.get('/pos/admin/customers', requireUser, requireRole('owner'), async (req, res) => {
  const q = req.query.q === undefined || req.query.q === '' ? '' : text(req.query.q, 'q', 60);
  const sort = req.query.sort ?? 'recent';
  if (!['recent', 'spent', 'debt'].includes(sort)) fail('sort', 'Sắp xếp theo recent, spent hoặc debt.');
  const customers = await repo.list(q, sort);
  // Điểm tính bằng đúng công thức lúc đổi điểm, để hai nơi không lệch nhau.
  const points = await loyalty.balances(customers.map((c) => c.phone));
  res.json({ data: customers.map((c) => ({ ...c, points: points.get(c.phone) ?? 0 })) });
});

module.exports = router;
