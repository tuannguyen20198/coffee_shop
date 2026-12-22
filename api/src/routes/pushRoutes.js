// Việc 25, 26: đăng ký / xóa mã điện thoại nhận thông báo đẩy (docs/api.md mục "Thông báo đẩy").
// Chỉ khách; mã chỉ gắn với chính người đang đăng nhập.
const express = require('express');
const { customerOnly } = require('./identity');
const { validationFailed } = require('../errors');
const pushTokenRepository = require('../repositories/pushTokenRepository');

const router = express.Router();

const PLATFORMS = ['android', 'ios'];
// Mã FCM: chữ, số và : _ - (thường khoảng 150–200 ký tự). Không nhận khoảng trắng.
const TOKEN_PATTERN = /^[A-Za-z0-9:_-]{1,4096}$/;
const isPlainObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);

function parseToken(value) {
  if (typeof value !== 'string' || !TOKEN_PATTERN.test(value)) {
    throw validationFailed({ token: 'Thiếu hoặc sai mã điện thoại (chỉ chữ, số và : _ -).' });
  }
  return value;
}

function parseRegisterInput(body) {
  if (!isPlainObject(body)) throw validationFailed({ body: 'Dữ liệu gửi lên phải là JSON object.' });
  const fields = {};
  for (const key of Object.keys(body)) if (!['token', 'platform'].includes(key)) fields[key] = 'Server không nhận ô này.';
  if (!PLATFORMS.includes(body.platform)) fields.platform = 'platform phải là android hoặc ios.';
  try {
    parseToken(body.token);
  } catch (err) {
    Object.assign(fields, err.details.fields);
  }
  if (Object.keys(fields).length > 0) throw validationFailed(fields);
  return { token: body.token, platform: body.platform };
}

// PUT /api/v1/me/push-tokens — đăng ký mã của điện thoại này. Gửi lại cùng mã vẫn 200 (chỉ làm mới giờ).
router.put('/me/push-tokens', ...customerOnly, async (req, res) => {
  const { token, platform } = parseRegisterInput(req.body);
  await pushTokenRepository.upsert({ userId: req.user.id, platform, token });
  res.json({ data: { registered: true } });
});

// DELETE /api/v1/me/push-tokens/{token} — bấm Đăng xuất. Mã không có (hoặc của người khác) vẫn trả removed: true.
router.delete('/me/push-tokens/:token', ...customerOnly, async (req, res) => {
  const token = parseToken(req.params.token);
  await pushTokenRepository.removeForUser(req.user.id, token);
  res.json({ data: { removed: true } });
});

module.exports = router;
