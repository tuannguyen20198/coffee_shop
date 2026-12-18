// Cấu hình đọc từ biến môi trường (file api/.env khi chạy npm run dev / npm start).
// Không ghi bí mật ở đây: địa chỉ database lấy từ DATABASE_URL.

function readTime(name, fallback) {
  const value = process.env[name] || fallback;
  if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(value)) {
    throw new Error(`${name} phải có dạng HH:MM, đang là "${value}"`);
  }
  return value;
}

function readInt(name, fallback) {
  const raw = process.env[name];
  if (raw === undefined || raw === '') return fallback;
  const value = Number(raw);
  if (!Number.isInteger(value) || value <= 0) throw new Error(`${name} phải là số nguyên dương, đang là "${raw}"`);
  return value;
}

module.exports = {
  port: Number(process.env.PORT) || 3000,
  // 0.0.0.0 = nghe mọi card mạng, để máy ảo Android (10.0.2.2) và điện thoại cùng Wi-Fi gọi vào được.
  host: process.env.HOST || '0.0.0.0',
  databaseUrl: process.env.DATABASE_URL,
  openTime: readTime('OPEN_TIME', '06:30'),
  closeTime: readTime('CLOSE_TIME', '21:00'),
  timeZone: 'Asia/Ho_Chi_Minh',

  // Đăng nhập (ADR 0003). Khóa ký vé đọc lúc dùng, để server vẫn bật được (xem thực đơn) khi chưa đặt.
  get authSecret() {
    const secret = process.env.AUTH_SECRET;
    if (!secret || secret.length < 32) throw new Error('Chưa đặt AUTH_SECRET (ít nhất 32 ký tự) trong api/.env');
    return secret;
  },
  accessTokenSeconds: 15 * 60, // vé ngắn 15 phút
  refreshTokenDays: 30, // vé dài 30 ngày
  // [ĐOÁN, chờ chủ quán chốt] luật mã 6 số — người dùng chọn 5 phút · 5 lần · 60 giây.
  otpTtlSeconds: readInt('OTP_TTL_SECONDS', 5 * 60),
  otpMaxAttempts: readInt('OTP_MAX_ATTEMPTS', 5),
  otpResendSeconds: readInt('OTP_RESEND_SECONDS', 60),
  // Chưa chọn hãng gửi email: "console" = in mã ra log server (chỉ dùng khi phát triển).
  emailMode: process.env.EMAIL_MODE || 'console',
};
