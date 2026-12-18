// Máy chủ API của CàPhê Go (Node + Express).
// Chia ba phần: routes/ (nhận và kiểm), services/ (tính toán), repositories/ (đọc ghi dữ liệu).
const express = require('express');
const config = require('./config');
const { AppError, validationFailed, notFound, internalError, toBody } = require('./errors');
const menuRoutes = require('./routes/menuRoutes');
const orderRoutes = require('./routes/orderRoutes');
const authRoutes = require('./routes/authRoutes');

const app = express();
const api = express.Router();

app.use(express.json({ limit: '20kb' }));

// GET /api/v1/health — kiểm tra máy chủ còn sống.
api.get('/health', (req, res) => {
  res.json({ data: { status: 'ok' } });
});

api.use(authRoutes);
api.use(menuRoutes);
api.use(orderRoutes);

app.use('/api/v1', api);

// Địa chỉ không có.
app.use((req, res, next) => next(notFound()));

// Mọi lỗi đi qua đây để trả đúng khuôn { error: { code, message, details? } }.
// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  let appErr = err;
  if (!(err instanceof AppError)) {
    if (err.type === 'entity.parse.failed') appErr = validationFailed({ body: 'Dữ liệu gửi lên không phải JSON hợp lệ.' });
    else if (err.type === 'entity.too.large') appErr = validationFailed({ body: 'Dữ liệu gửi lên quá lớn.' });
    else {
      console.error(err);
      appErr = internalError();
    }
  }
  res.status(appErr.status).json(toBody(appErr));
});

// Chỉ mở cổng khi chạy trực tiếp (npm run dev / npm start).
// Test thì nạp `app` và tự mở một cổng tạm.
if (require.main === module) {
  app.listen(config.port, config.host, () => {
    console.log(`CàPhê Go API đang chạy: http://localhost:${config.port}/api/v1/health (nghe ở ${config.host})`);
  });
}

module.exports = app;
