// Đăng nhập bằng mã email (việc 1–5) và xóa tài khoản (việc 6), theo ADR 0003.
const config = require('../config');
const { AppError } = require('../errors');
const db = require('../repositories/db');
const otpRepository = require('../repositories/otpRepository');
const refreshTokenRepository = require('../repositories/refreshTokenRepository');
const userRepository = require('../repositories/userRepository');
const deviceRepository = require('../repositories/deviceRepository');
const tokens = require('./tokens');
const emailSender = require('./emailSender');
const { toVnIso } = require('./time');

const refreshInvalid = () =>
  new AppError(401, 'REFRESH_INVALID', 'Phiên đăng nhập đã hết, bạn đăng nhập lại nhé.');

// Việc 1: gửi mã. Phải chờ otpResendSeconds kể từ lần gửi trước.
async function requestOtp(email) {
  return db.withTransaction(async (client) => {
    await otpRepository.lockEmail(client, email);
    const last = await otpRepository.findLatest(client, email);
    if (last) {
      const waited = (Date.now() - last.created_at.getTime()) / 1000;
      if (waited < config.otpResendSeconds) {
        const retryAfter = Math.ceil(config.otpResendSeconds - waited);
        throw new AppError(429, 'OTP_TOO_SOON', `Bạn chờ ${retryAfter} giây rồi gửi lại mã nhé.`, {
          retry_after_seconds: retryAfter,
        });
      }
    }
    const code = tokens.newOtpCode();
    await otpRepository.insert(client, { email, codeHash: tokens.hashOtp(email, code), ttlSeconds: config.otpTtlSeconds });
    // Gửi trong giao dịch: gửi lỗi thì không lưu mã, khách bấm gửi lại được ngay.
    try {
      await emailSender.send(email, code);
    } catch (err) {
      console.error(err);
      throw new AppError(502, 'EMAIL_SEND_FAILED', 'Chưa gửi được email, bạn thử lại sau ít phút nhé.');
    }
    return { sent: true, resend_after_seconds: config.otpResendSeconds };
  });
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
    const pair = await issueTokens(client, user);
    return { data: { ...pair, user: { id: user.id, email: user.email, role: user.role } } };
  });
  if (result.failure) throw result.failure;
  return result.data;
}

function tooManyAttempts() {
  return new AppError(429, 'OTP_TOO_MANY_ATTEMPTS', 'Bạn nhập sai quá nhiều lần, bấm gửi lại để nhận mã mới nhé.');
}

// Việc 3: đổi vé. Vé dài cũ bị hủy; dùng lại vé đã hủy → REFRESH_INVALID.
async function refresh(refreshToken) {
  return db.withTransaction(async (client) => {
    const row = await refreshTokenRepository.findForUpdate(client, tokens.hashRefreshToken(refreshToken));
    if (!row || row.revoked_at || row.expires_at <= new Date() || row.deleted_at) throw refreshInvalid();
    await refreshTokenRepository.revoke(client, row.id);
    return issueTokens(client, { id: row.user_id, role: row.role });
  });
}

// Việc 4: đăng xuất máy này. Vé sai, đã hủy hay bấm lại đều trả cùng kết quả.
async function logout(refreshToken) {
  await db.withTransaction(async (client) => {
    const row = await refreshTokenRepository.findForUpdate(client, tokens.hashRefreshToken(refreshToken));
    if (row) await refreshTokenRepository.revoke(client, row.id);
  });
  return { logged_out: true };
}

// Việc 6: xóa tài khoản. Hủy mọi vé, xóa máy nhận thông báo.
// [ĐOÁN, chờ chủ quán chốt] tạm cho xóa cả khi còn đơn chưa xong (chưa dùng ACCOUNT_HAS_OPEN_ORDERS);
// điểm và đơn cũ giữ nguyên trong sổ.
async function deleteAccount(userId) {
  await db.withTransaction(async (client) => {
    await userRepository.lockById(client, userId);
    await refreshTokenRepository.revokeAllForUser(client, userId);
    await deviceRepository.deleteAllForUser(client, userId);
    await userRepository.softDelete(client, userId);
  });
  return { deleted: true };
}

module.exports = { requestOtp, verifyOtp, refresh, logout, deleteAccount };
