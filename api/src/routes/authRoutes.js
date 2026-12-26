// Việc 1–6: đăng nhập bằng mã email, giữ đăng nhập, đăng xuất, xem mình là ai, xóa tài khoản.
const express = require('express');
const { requireUser, customerOnly } = require('./identity');
const { parseOtpRequest, parseOtpVerify, parseRefreshToken } = require('./authValidation');
const { parseEmptyBody } = require('./orderValidation');
const authService = require('../services/authService');

const router = express.Router();

// POST /api/v1/auth/otp — ai cũng gọi được. Luôn trả cùng một câu (trừ khi xin quá nhiều lần: 429).
// req.ip là địa chỉ máy gọi tới; đặt sau proxy thì phải bật "trust proxy" của Express mới đúng IP khách.
router.post('/auth/otp', async (req, res) => {
  const email = parseOtpRequest(req.body);
  res.json({ data: await authService.requestOtp(email, req.ip) });
});

// POST /api/v1/auth/otp/verify — ai cũng gọi được.
router.post('/auth/otp/verify', async (req, res) => {
  const { email, code } = parseOtpVerify(req.body);
  res.json({ data: await authService.verifyOtp(email, code) });
});

// POST /api/v1/auth/refresh — vé dài chính là bằng chứng đã đăng nhập (vé ngắn có thể đã hết hạn).
router.post('/auth/refresh', async (req, res) => {
  res.json({ data: await authService.refresh(parseRefreshToken(req.body)) });
});

// POST /api/v1/auth/logout — bấm lại vẫn trả logged_out: true.
router.post('/auth/logout', async (req, res) => {
  res.json({ data: await authService.logout(parseRefreshToken(req.body)) });
});

// GET /api/v1/me
router.get('/me', requireUser, (req, res) => {
  res.json({ data: { id: req.user.id, email: req.user.email, role: req.user.role, ...(req.user.is_super_admin && { super_admin: true }) } });
});

// DELETE /api/v1/me — chỉ khách (UC02).
router.delete('/me', ...customerOnly, async (req, res) => {
  parseEmptyBody(req.body);
  res.json({ data: await authService.deleteAccount(req.user.id) });
});

module.exports = router;
