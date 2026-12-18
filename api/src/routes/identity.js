// TẠM THỜI, chưa có đăng nhập: biết khách nào qua header X-User-Id (id trong bảng users).
// Khi làm đăng nhập (ADR 0003) chỉ thay hàm này bằng kiểm `Authorization: Bearer <access_token>`.
const userRepository = require('../repositories/userRepository');
const { unauthenticated } = require('../errors');

async function requireUser(req, res, next) {
  const raw = req.get('x-user-id');
  if (!raw || !/^[1-9]\d{0,15}$/.test(raw)) return next(unauthenticated());
  const user = await userRepository.findActiveById(Number(raw));
  if (!user) return next(unauthenticated());
  req.user = user;
  next();
}

module.exports = { requireUser };
