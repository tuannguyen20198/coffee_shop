// Kiểm biến môi trường lúc server khởi động (npm run dev / npm start / docker).
// Danh sách đầy đủ và chú thích từng biến: api/.env.example.
// Hàm thuần: nhận một object env, trả danh sách lỗi (câu tiếng Việt). Chỉ nêu tên biến,
// không bao giờ in giá trị (có thể là mật khẩu, khóa).

const fs = require('node:fs');
const path = require('node:path');

const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;

function isPositiveInt(raw) {
  return Number.isInteger(Number(raw)) && Number(raw) > 0;
}

function checkEnv(env = process.env) {
  const problems = [];
  const has = (name) => typeof env[name] === 'string' && env[name].trim() !== '';

  // Bắt buộc
  if (!has('DATABASE_URL')) {
    problems.push('Thiếu DATABASE_URL (địa chỉ PostgreSQL, dạng postgres://tên:mật_khẩu@máy:5432/database).');
  } else if (!/^postgres(ql)?:\/\//.test(env.DATABASE_URL.trim())) {
    problems.push('DATABASE_URL phải bắt đầu bằng postgres:// hoặc postgresql://.');
  }
  if (!has('AUTH_SECRET')) {
    problems.push('Thiếu AUTH_SECRET (khóa ký vé đăng nhập, tạo bằng: openssl rand -hex 32).');
  } else if (env.AUTH_SECRET.length < 32) {
    problems.push('AUTH_SECRET quá ngắn: cần ít nhất 32 ký tự (tạo bằng: openssl rand -hex 32).');
  }

  // Không bắt buộc, nhưng có đặt thì phải đúng dạng
  if (has('PORT')) {
    const port = Number(env.PORT);
    if (!Number.isInteger(port) || port < 1 || port > 65535) problems.push('PORT phải là số cổng 1–65535.');
  }
  for (const name of ['OPEN_TIME', 'CLOSE_TIME']) {
    if (has(name) && !TIME.test(env[name])) problems.push(`${name} phải có dạng HH:MM (vd 06:30).`);
  }
  for (const name of ['OTP_TTL_SECONDS', 'OTP_MAX_ATTEMPTS', 'OTP_RATE_LIMIT', 'OTP_RATE_WINDOW_SECONDS']) {
    if (has(name) && !isPositiveInt(env[name])) problems.push(`${name} phải là số nguyên dương.`);
  }

  // Gửi email mã đăng nhập: cùng luật với src/config.js (không đặt EMAIL_MODE: có SMTP_HOST thì smtp).
  const emailMode = has('EMAIL_MODE') ? env.EMAIL_MODE.trim() : has('SMTP_HOST') ? 'smtp' : 'file';
  if (emailMode === 'smtp') {
    const missing = ['SMTP_HOST', 'SMTP_PORT', 'SMTP_USER', 'SMTP_PASS', 'SMTP_FROM'].filter((n) => !has(n));
    if (missing.length > 0) problems.push(`EMAIL_MODE=smtp nhưng thiếu: ${missing.join(', ')}.`);
  } else if (emailMode === 'file') {
    if (env.NODE_ENV === 'production') {
      problems.push('EMAIL_MODE=file chỉ dùng khi phát triển; máy chủ thật (NODE_ENV=production) phải dùng EMAIL_MODE=smtp.');
    }
  } else {
    problems.push('EMAIL_MODE chỉ nhận "smtp" hoặc "file".');
  }

  // Thông báo đẩy: không bắt buộc. Có đặt thì file phải có thật (chỉ kiểm có file, không mở đọc nội dung).
  if (has('FIREBASE_KEY_PATH')) {
    const keyPath = path.resolve(__dirname, '..', env.FIREBASE_KEY_PATH.trim());
    let isFile = false;
    try {
      isFile = fs.statSync(keyPath).isFile();
    } catch {
      isFile = false;
    }
    if (!isFile) problems.push('FIREBASE_KEY_PATH trỏ tới file không có (đường dẫn tương đối tính từ thư mục api/); bỏ trống nếu chưa dùng thông báo đẩy.');
  }

  return problems;
}

// Gọi ở đầu server.js khi chạy thật: có lỗi thì in rõ từng dòng rồi thoát (mã 1), không bật nửa vời.
function assertEnv(env = process.env, { log = console.error, exit = process.exit } = {}) {
  const problems = checkEnv(env);
  if (problems.length === 0) return true;
  log(
    [
      'Không khởi động được: cấu hình trong api/.env chưa đúng.',
      ...problems.map((p) => `  - ${p}`),
      'Xem danh sách biến và chú thích ở api/.env.example.',
    ].join('\n'),
  );
  exit(1);
  return false;
}

module.exports = { checkEnv, assertEnv };
