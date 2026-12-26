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

function resolveKeyPath(raw) {
  const value = (raw || '').trim();
  if (value === '') return null;
  return require('node:path').resolve(__dirname, '..', value);
}

module.exports = {
  port: Number(process.env.PORT) || 3000,
  // 0.0.0.0 = nghe mọi card mạng, để máy ảo Android (10.0.2.2) và điện thoại cùng Wi-Fi gọi vào được.
  host: process.env.HOST || '0.0.0.0',
  databaseUrl: process.env.DATABASE_URL,
  openTime: readTime('OPEN_TIME', '06:30'),
  closeTime: readTime('CLOSE_TIME', '21:00'),
  timeZone: 'Asia/Ho_Chi_Minh',
  // Địa chỉ khách ngoài mạng dùng để vào (in trong mã QR), ví dụ https://app.vn. Trống: theo địa chỉ đang mở.
  publicUrl: (process.env.PUBLIC_URL || '').replace(/\/+$/, ''),
  // Đơn đặt trước của app cà phê (một quán). Bản nhiều quán để trống.
  get cafeRoutes() { return process.env.CAFE_ROUTES === 'on'; },

  // Đăng nhập (ADR 0003). Khóa ký vé đọc lúc dùng, để server vẫn bật được (xem thực đơn) khi chưa đặt.
  get authSecret() {
    const secret = process.env.AUTH_SECRET;
    if (!secret || secret.length < 32) throw new Error('Chưa đặt AUTH_SECRET (ít nhất 32 ký tự) trong api/.env');
    return secret;
  },
  accessTokenSeconds: 15 * 60, // vé ngắn 15 phút
  refreshTokenDays: 30, // vé dài 30 ngày
  // Luật mã 6 số: sống 5 phút, nhập sai tối đa 5 lần.
  otpTtlSeconds: readInt('OTP_TTL_SECONDS', 5 * 60),
  otpMaxAttempts: readInt('OTP_MAX_ATTEMPTS', 5),
  // Xin mã: mỗi email và mỗi IP tối đa 5 lần trong 15 phút.
  otpRateLimit: readInt('OTP_RATE_LIMIT', 5),
  otpRateWindowSeconds: readInt('OTP_RATE_WINDOW_SECONDS', 15 * 60),
  // Gửi email: "smtp" = gửi thật qua SMTP (src/du-lieu/gui-email.js, đọc SMTP_*);
  // "file" = ghi thư vào hộp thư giả trên máy (EMAIL_MAILBOX_DIR, mặc định api/.dev-mailbox/, đã chặn Git),
  // chỉ dùng khi phát triển. Không đặt EMAIL_MODE: có SMTP_HOST thì "smtp", không thì "file".
  // Không bao giờ in mã ra log.
  emailMode: process.env.EMAIL_MODE || (process.env.SMTP_HOST ? 'smtp' : 'file'),
  emailFrom: process.env.EMAIL_FROM || 'CàPhê Go <no-reply@caphego.local>',
  emailMailboxDir: process.env.EMAIL_MAILBOX_DIR || require('node:path').join(__dirname, '..', '.dev-mailbox'),

  // Thông báo đẩy (Firebase): đường dẫn file khóa tài khoản dịch vụ, đọc từ FIREBASE_KEY_PATH.
  // Chỉ giữ đường dẫn; nội dung khóa chỉ đọc lúc gửi thông báo, không bao giờ ghi ra log.
  // Bỏ trống = chưa gửi thông báo đẩy (null). Đường dẫn tương đối tính từ thư mục api/.
  firebaseKeyPath: resolveKeyPath(process.env.FIREBASE_KEY_PATH),
};
