// Máy chủ API của CàPhê Go (Node + Express).
const express = require('express');

const app = express();
const api = express.Router();

// GET /api/v1/health — kiểm tra máy chủ còn sống.
api.get('/health', (req, res) => {
  res.json({ data: { status: 'ok' } });
});

app.use('/api/v1', api);

// Cổng lấy từ biến môi trường PORT (file .env), mặc định 3000.
const PORT = Number(process.env.PORT) || 3000;

// Chỉ mở cổng khi chạy trực tiếp (npm run dev / npm start).
// Test thì nạp `app` và tự mở một cổng tạm.
if (require.main === module) {
  app.listen(PORT, () => {
    console.log(`CàPhê Go API đang chạy: http://localhost:${PORT}/api/v1/health`);
  });
}

module.exports = app;
