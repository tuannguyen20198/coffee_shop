// Biết ai đang gọi: `Authorization: Bearer <access_token>` (ADR 0003).
// Kiểm chữ ký vé, rồi xem tài khoản còn không (đã xóa thì mọi vé đều 401 — docs/api.md).
const userRepository = require('../repositories/userRepository');
const { verifyAccessToken } = require('../services/tokens');
const { AppError, unauthenticated } = require('../errors');
const { allowed } = require('../services/permissions');
const { withRole, assertOpen } = require('../services/shopService');

async function requireUser(req, res, next) {
  const match = /^Bearer ([A-Za-z0-9._~+/=-]+)$/.exec(req.get('authorization') || '');
  if (!match) return next(unauthenticated());
  const userId = verifyAccessToken(match[1]);
  if (!userId) return next(unauthenticated());
  const user = await userRepository.findActiveById(userId);
  if (!user) return next(unauthenticated());
  req.user = await withRole(user); // vai trò ở quán này, lấy từ database, không tin vai trò ghi trong vé
  if (req.user.role !== 'customer' && req.path.startsWith('/pos/')) await assertOpen();
  next();
}

// Đúng người nhưng sai vai trò → 403. Chủ quán làm được mọi việc của nhân viên.
function requireRole(...roles) {
  return (req, res, next) => {
    if (roles.includes(req.user.role)) return next();
    next(new AppError(403, 'FORBIDDEN', 'Tài khoản của bạn không làm được việc này.'));
  };
}

const forbidden = () => new AppError(403, 'FORBIDDEN', 'Tài khoản của bạn không làm được việc này.');

// Chủ quán, hoặc nhân viên có ít nhất một trong các quyền.
const can = (...any) => [requireUser, async (req, res, next) => {
  next((await allowed(req.user, ...any)) ? undefined : forbidden());
}];

const customerOnly = [requireUser, requireRole('customer')];
const staffOnly = [requireUser, requireRole('staff', 'owner')];

module.exports = { requireUser, requireRole, customerOnly, staffOnly, can, forbidden };
