// Vé và mã đăng nhập (ADR 0003): ký / kiểm vé ngắn, tạo và xáo vé dài, tạo và xáo mã 6 số.
const crypto = require('node:crypto');
const jwt = require('jsonwebtoken');
const config = require('../config');

const ISSUER = 'caphego-api';

// Vé ngắn 15 phút, ký HS256 bằng AUTH_SECRET. Server kiểm chữ ký, không tra sổ.
function signAccessToken(user, now = new Date()) {
  const iat = Math.floor(now.getTime() / 1000);
  const exp = iat + config.accessTokenSeconds;
  const token = jwt.sign({ sub: String(user.id), role: user.role, iat, exp }, config.authSecret, {
    algorithm: 'HS256',
    issuer: ISSUER,
  });
  return { token, expiresAt: new Date(exp * 1000) };
}

// Trả { userId, expiresAt }, hoặc null nếu vé sai chữ ký, sai thuật toán, hết hạn.
function readAccessToken(token) {
  try {
    const payload = jwt.verify(token, config.authSecret, { algorithms: ['HS256'], issuer: ISSUER });
    const id = Number(payload.sub);
    if (!Number.isSafeInteger(id) || id <= 0) return null;
    return { userId: id, expiresAt: new Date(payload.exp * 1000) };
  } catch {
    return null;
  }
}

// Trả id người dùng, hoặc null nếu vé sai chữ ký, sai thuật toán, hết hạn.
const verifyAccessToken = (token) => readAccessToken(token)?.userId ?? null;

// Vé dài: 32 byte ngẫu nhiên. Sổ chỉ giữ SHA-256 (vé đủ dài, không đoán ngược được).
const newRefreshToken = () => crypto.randomBytes(32).toString('base64url');
const hashRefreshToken = (token) => crypto.createHash('sha256').update(token).digest('hex');

// Mã 6 số. Xáo bằng HMAC có khóa bí mật + email: chỉ có 1 triệu mã, nên không có khóa thì
// người đọc được sổ cũng không thử ngược ra mã được.
const newOtpCode = () => String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');
const hashOtp = (email, code) =>
  crypto.createHmac('sha256', config.authSecret).update(`${email.toLowerCase()}:${code}`).digest('hex');

// So hai chuỗi hex cùng độ dài mà không lộ thời gian.
function sameHash(a, b) {
  const x = Buffer.from(a, 'hex');
  const y = Buffer.from(b, 'hex');
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}

module.exports = {
  signAccessToken, verifyAccessToken, readAccessToken, newRefreshToken, hashRefreshToken, newOtpCode, hashOtp, sameHash,
};
