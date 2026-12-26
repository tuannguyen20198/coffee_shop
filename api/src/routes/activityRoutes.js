// Nhật ký hoạt động (chỉ chủ quán): hủy đơn, bỏ món, đổi giá, mã giảm giá, nhân viên, cài đặt.
const express = require('express');
const { requireUser, requireRole } = require('./identity');
const activity = require('../services/activityService');
const { day } = require('./posInput');

const router = express.Router();

router.get('/pos/admin/activity', requireUser, requireRole('owner'), async (req, res) => {
  res.json({ data: await activity.list(day(req.query.date)) });
});

module.exports = router;
