// Máy chủ API của CàPhê Go (Node + Express).
// Chia ba phần: routes/ (nhận và kiểm), services/ (tính toán), repositories/ (đọc ghi dữ liệu).

// Chạy thật thì kiểm biến môi trường trước mọi thứ khác: thiếu biến bắt buộc là dừng ngay với câu báo rõ,
// không đợi tới lúc khách đăng nhập mới lỗi (src/env.js). Test nạp file này thì bỏ qua bước kiểm.
if (require.main === module) require('./env').assertEnv();

const path = require('node:path');
const express = require('express');
const swaggerUi = require('swagger-ui-express');
const config = require('./config');
const { AppError, validationFailed, notFound, internalError, toBody } = require('./errors');
const menuRoutes = require('./routes/menuRoutes');
const orderRoutes = require('./routes/orderRoutes');
const authRoutes = require('./routes/authRoutes');
const liveRoutes = require('./routes/liveRoutes');
const posHub = require('./services/posHub');
const shopContext = require('./routes/shopContext');
const shopRoutes = require('./routes/shopRoutes');
const adminRoutes = require('./routes/adminRoutes');
const supportRoutes = require('./routes/supportRoutes');
const tableOrderRoutes = require('./routes/tableOrderRoutes');
const pageRoutes = require('./routes/pageRoutes');
const pushRoutes = require('./routes/pushRoutes');
const posRoutes = require('./routes/posRoutes');
const stockRoutes = require('./routes/stockRoutes');
const settingsRoutes = require('./routes/settingsRoutes');
const onlineRoutes = require('./routes/onlineRoutes');
const tableRoutes = require('./routes/tableRoutes');
const shiftRoutes = require('./routes/shiftRoutes');
const activityRoutes = require('./routes/activityRoutes');
const debtRoutes = require('./routes/debtRoutes');
const customerRoutes = require('./routes/customerRoutes');
const supplierRoutes = require('./routes/supplierRoutes');
const attendanceRoutes = require('./routes/attendanceRoutes');
const zoneRoutes = require('./routes/zoneRoutes');
const kitchenRoutes = require('./routes/kitchenRoutes');
const db = require('./repositories/db');
const { createShutdown } = require('./shutdown');

const app = express();
const api = express.Router();

app.use(express.json({ limit: '20kb' }));

// GET /api/v1/health — kiểm tra máy chủ còn sống.
api.get('/health', (req, res) => {
  res.json({ data: { status: 'ok' } });
});

api.use(shopContext); // từ đây trở đi mọi câu SQL chỉ thấy dữ liệu của một quán
api.use(authRoutes);
api.use(posHub.notifyAfterWrite); // việc ghi thành công thì báo quầy (kênh /pos/live)
// Đơn đặt trước của app cà phê chưa tách theo quán nên bản nhiều quán tắt, trừ khi đặt CAFE_ROUTES=on.
if (config.cafeRoutes) {
  api.use(menuRoutes);
  api.use(orderRoutes);
  api.use(liveRoutes.router);
  api.use(pushRoutes);
}
api.use(shopRoutes);
api.use(adminRoutes);
api.use(supportRoutes);
api.use(tableOrderRoutes);
api.use(posRoutes);
api.use(stockRoutes);
api.use(settingsRoutes);
api.use(onlineRoutes);
api.use(tableRoutes);
api.use(shiftRoutes);
api.use(activityRoutes);
api.use(debtRoutes);
api.use(customerRoutes);
api.use(supplierRoutes);
api.use(attendanceRoutes);
api.use(zoneRoutes);
api.use(kitchenRoutes);

app.use('/api/v1', api);

// Trang tài liệu Swagger: http://localhost:3000/docs (đọc api/openapi.yaml, chỉ để xem và thử gọi).
// Nằm ngoài /api/v1 nên không đổi cách các việc cũ chạy.
const OPENAPI_FILE = path.join(__dirname, '..', 'openapi.yaml');
app.get('/docs/openapi.yaml', (req, res) => {
  res.type('text/yaml').sendFile(OPENAPI_FILE);
});
app.use(
  '/docs',
  swaggerUi.serve,
  swaggerUi.setup(null, {
    customSiteTitle: 'CàPhê Go API',
    swaggerOptions: { url: '/docs/openapi.yaml', persistAuthorization: true },
  }),
);

app.use(pageRoutes.router); // đặt trước thư mục public để / là trang giới thiệu

// Bản web (PWA) của quầy, dựng bằng scripts/build-web.sh. Chưa dựng thì thư mục không có và bước này bỏ qua.
app.use(express.static(path.join(__dirname, '..', 'public')));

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
// Test thì nạp `app`, tự mở một cổng tạm và gắn kênh WebSocket (tests/helpers.js).
if (require.main === module) {
  const server = app.listen(config.port, config.host, () => {
    console.log(`CàPhê Go API đang chạy: http://localhost:${config.port}/api/v1/health (nghe ở ${config.host})`);
  });
  // Kênh WebSocket báo tin đơn: ws://localhost:3000/api/v1/orders/{order_code}/live
  const wss = liveRoutes.attachLive(server);

  // docker stop / máy chủ triển khai gửi SIGTERM; Ctrl+C gửi SIGINT. Dừng gọn thay vì bị giết ngang (src/shutdown.js).
  const shutdown = createShutdown({ server, wss, closeDb: db.close });
  process.on('SIGTERM', () => shutdown('SIGTERM'));
  process.on('SIGINT', () => shutdown('SIGINT'));
}

module.exports = app;
