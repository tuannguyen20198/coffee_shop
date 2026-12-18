// Cấu hình đọc từ biến môi trường (file api/.env khi chạy npm run dev / npm start).
// Không ghi bí mật ở đây: địa chỉ database lấy từ DATABASE_URL.

function readTime(name, fallback) {
  const value = process.env[name] || fallback;
  if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(value)) {
    throw new Error(`${name} phải có dạng HH:MM, đang là "${value}"`);
  }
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
};
