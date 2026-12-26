// Đăng nhập bằng mã email (việc 1–5) và xóa tài khoản (việc 6), theo ADR 0003.
const { roleFor, membershipsOf } = require('./shopService');
const config = require('../config');
const { AppError } = require('../errors');
const db = require('../repositories/db');
const otpRepository = require('../repositories/otpRepository');
const refreshTokenRepository = require('../repositories/refreshTokenRepository');
const userRepository = require('../repositories/userRepository');
const deviceRepository = require('../repositories/deviceRepository');
const pushTokenRepository = require('../repositories/pushTokenRepository');
const tokens = require('./tokens');
const emailSender = require('./emailSender');
const { createRateLimiter } = require('./rateLimiter');
const { toVnIso } = require('./time');

const refreshInvalid = () =>
  new AppError(401, 'REFRESH_INVALID', 'Phiên đăng nhập đã hết, bạn đăng nhập lại nhé.');

// Việc 1 luôn trả đúng câu này: không ai dò được email nào có tài khoản, email nào gõ sai.
const OTP_REQUESTED = { message: 'Nếu email hợp lệ, mã đã được gửi.' };

// Lượt xin mã theo IP (giữ trong bộ nhớ, xem rateLimiter.js). Test gọi otpIpLimiter.reset().
const otpIpLimiter = createRateLimiter({
  limit: config.otpRateLimit,
  windowMs: config.otpRateWindowSeconds * 1000,
});

function tooManyOtpRequests(retryAfterSeconds) {
  const windowMinutes = Math.round(config.otpRateWindowSeconds / 60);
  const waitMinutes = Math.max(1, Math.ceil(retryAfterSeconds / 60));
  return new AppError(
    429,
    'OTP_RATE_LIMITED',
    `Bạn đã xin mã quá ${config.otpRateLimit} lần trong ${windowMinutes} phút, thử lại sau ${waitMinutes} phút nhé.`,
    { retry_after_seconds: retryAfterSeconds },
  );
}

// Việc 1: xin mã. email = null khi sai định dạng: không gửi gì nhưng vẫn trả cùng câu.
// Mỗi lần gọi (kể cả email sai, kể cả bị chặn vì email) tính một lượt cho IP.
async function requestOtp(email, ip) {
  const byIp = otpIpLimiter.hit(ip || 'unknown');
  if (!byIp.allowed) throw tooManyOtpRequests(byIp.retryAfterSeconds);
  if (email === null) return OTP_REQUESTED;

  try {
    await db.withTransaction(async (client) => {
      await otpRepository.lockEmail(client, email);
      const recent = await otpRepository.countRecent(client, email, config.otpRateWindowSeconds);
      if (recent.count >= config.otpRateLimit) throw tooManyOtpRequests(recent.retry_after_seconds);
      const code = tokens.newOtpCode();
      await otpRepository.insert(client, { email, codeHash: tokens.hashOtp(email, code), ttlSeconds: config.otpTtlSeconds });
      // Gửi trong giao dịch: gửi lỗi thì mã không được lưu và không tính vào lượt của email.
      await emailSender.send(email, code);
    });
  } catch (err) {
    if (err instanceof AppError) throw err;
    // Gửi lỗi vẫn trả cùng câu. Chỉ ghi lỗi của hãng email, không bao giờ ghi mã.
    console.error('Gửi mã đăng nhập lỗi:', err.message);
  }
  return OTP_REQUESTED;
}

// Cấp cặp vé mới (dùng khi đăng nhập và khi đổi vé).
async function issueTokens(client, user) {
  const access = tokens.signAccessToken(user);
  const refreshToken = tokens.newRefreshToken();
  await refreshTokenRepository.insert(client, {
    userId: user.id,
    tokenHash: tokens.hashRefreshToken(refreshToken),
    days: config.refreshTokenDays,
  });
  return { access_token: access.token, access_expires_at: toVnIso(access.expiresAt), refresh_token: refreshToken };
}

// Việc 2: nhập mã. Chỉ mã mới nhất của email còn dùng được.
async function verifyOtp(email, code) {
  // Lần nhập sai phải được ghi lại (COMMIT) rồi mới báo lỗi, nên lỗi mã trả qua `failure`, không ném trong giao dịch.
  const result = await db.withTransaction(async (client) => {
    await otpRepository.lockEmail(client, email);
    const otp = await otpRepository.findLatest(client, email);
    if (!otp || otp.used_at || otp.expires_at <= new Date()) {
      return { failure: new AppError(400, 'OTP_EXPIRED', 'Mã đã hết hạn, bạn bấm gửi lại mã nhé.') };
    }
    if (otp.attempt_count >= config.otpMaxAttempts) {
      return { failure: tooManyAttempts() };
    }
    if (!tokens.sameHash(otp.code_hash, tokens.hashOtp(email, code))) {
      const attempts = await otpRepository.addAttempt(client, otp.id);
      const left = config.otpMaxAttempts - attempts;
      return {
        failure:
          left <= 0
            ? tooManyAttempts()
            : new AppError(400, 'OTP_WRONG', `Mã không đúng, bạn còn ${left} lần thử.`, { attempts_left: left }),
      };
    }
    await otpRepository.markUsed(client, otp.id);
    const user = (await userRepository.findActiveByEmail(client, email)) || (await userRepository.createCustomer(client, email));
    if (user.blocked_at) {
      return { failure: new AppError(403, 'ACCOUNT_BLOCKED', 'Tài khoản đang bị khóa. Liên hệ bên quản lý phần mềm.') };
    }
    const pair = await issueTokens(client, user);
    return { data: { ...pair, user: { id: user.id, email: user.email } } };
  });
  if (result.failure) throw result.failure;
  // Hỏi vai trò sau giao dịch: câu này cần thêm một kết nối, không giữ hai cái cùng lúc.
  result.data.user.role = await roleFor(result.data.user.id);
  return result.data;
}

function tooManyAttempts() {
  return new AppError(429, 'OTP_TOO_MANY_ATTEMPTS', 'Bạn nhập sai quá nhiều lần, bấm gửi lại để nhận mã mới nhé.');
}

// Việc 3: đổi vé. Vé dài cũ bị thu hồi, cấp cặp vé mới.
// Vé dài đã thu hồi mà bị dùng lại = có thể vé đã lọt ra ngoài → thu hồi mọi phiên của người đó.
// Việc thu hồi phải được ghi (COMMIT) rồi mới báo lỗi, nên lỗi trả qua `failure`, không ném trong giao dịch.
async function refresh(refreshToken) {
  const result = await db.withTransaction(async (client) => {
    const row = await refreshTokenRepository.findForUpdate(client, tokens.hashRefreshToken(refreshToken));
    if (!row || row.deleted_at) return { failure: refreshInvalid() };
    if (row.revoked_at) {
      await refreshTokenRepository.revokeAllForUser(client, row.user_id);
      return { failure: refreshInvalid() };
    }
    if (row.expires_at <= new Date()) return { failure: refreshInvalid() };
    await refreshTokenRepository.revoke(client, row.id);
    return { data: await issueTokens(client, { id: row.user_id, role: row.role }) };
  });
  if (result.failure) throw result.failure;
  return result.data;
}

// Việc 4: đăng xuất máy này. Vé sai, đã hủy hay bấm lại đều trả cùng kết quả.
async function logout(refreshToken) {
  await db.withTransaction(async (client) => {
    const row = await refreshTokenRepository.findForUpdate(client, tokens.hashRefreshToken(refreshToken));
    if (row) await refreshTokenRepository.revoke(client, row.id);
  });
  return { logged_out: true };
}

// Việc 6: xóa tài khoản. Hủy mọi vé, xóa máy nhận thông báo và mã thông báo đẩy (push_tokens).
// [ĐOÁN, chờ chủ quán chốt] tạm cho xóa cả khi còn đơn chưa xong (chưa dùng ACCOUNT_HAS_OPEN_ORDERS);
// điểm và đơn cũ giữ nguyên trong sổ.
async function deleteAccount(userId) {
  // Chủ hay nhân viên của bất kỳ quán nào đều không tự xóa được, kể cả khi đang đứng ở quán khác.
  if ((await membershipsOf(userId)).length > 0) throw new AppError(403, 'FORBIDDEN', 'Tài khoản của bạn không làm được việc này.');
  await db.withTransaction(async (client) => {
    await userRepository.lockById(client, userId);
    await refreshTokenRepository.revokeAllForUser(client, userId);
    await deviceRepository.deleteAllForUser(client, userId);
    await pushTokenRepository.deleteAllForUser(client, userId);
    await userRepository.softDelete(client, userId);
  });
  return { deleted: true };
}

module.exports = { requestOtp, verifyOtp, refresh, logout, deleteAccount, otpIpLimiter, OTP_REQUESTED };
