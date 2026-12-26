// Gọi món theo bàn: khách (không đăng nhập) gửi, quầy nhận hoặc từ chối, chủ quán in mã.
const express = require('express');
const { can } = require('./identity');
const service = require('../services/tableOrderService');
const repo = require('../repositories/tableRequestRepository');
const online = require('../services/onlineService');
const db = require('../repositories/db');
const shops = require('../repositories/shopRepository');
const activityRepo = require('../repositories/activityRepository');
const config = require('../config');
const { AppError } = require('../errors');
const { parseItems } = require('./posRoutes');
const { object, text, id } = require('./posInput');

const router = express.Router();
const serve = can('tables');
const manage = can('settings');
const send = (res, data, status = 200) => res.status(status).json({ data });
const origin = (req) => config.publicUrl || `${req.protocol}://${req.get('host')}`;

router.get('/shop/table/:token', async (req, res) => {
  online.limit('lookup', req.ip);
  send(res, { name: (await service.table(req.params.token)).name });
});

router.post('/shop/table/:token/orders', async (req, res) => {
  online.limit('order', req.ip);
  const b = object(req.body, ['request_id', 'items'], 'body');
  const { request, created } = await service.submit(req.params.token, {
    requestId: text(b.request_id, 'request_id', 100), items: parseItems(b.items),
  });
  send(res, request, created ? 201 : 200);
});

router.get('/pos/table-requests', ...serve, async (req, res) => send(res, await repo.pending()));
router.post('/pos/table-requests/:id/accept', ...serve, async (req, res) => {
  await service.accept(req.user.id, id(req.params.id, 'id'));
  send(res, await repo.pending());
});
router.post('/pos/table-requests/:id/reject', ...serve, async (req, res) => {
  await service.reject(req.user.id, id(req.params.id, 'id'));
  send(res, await repo.pending());
});

router.get('/pos/admin/table-qr', ...manage, async (req, res) => {
  const shopId = db.currentShop().shopId;
  const { slug } = await shops.profile(shopId);
  send(res, {
    print_url: `${origin(req)}/print/tables?k=${service.signPrintKey(shopId)}`,
    tables: (await repo.tablesWithToken()).map((t) => ({ id: t.id, name: t.name, link: `${origin(req)}/shop/${slug}?ban=${t.qr_token}` })),
  });
});

// Mã bị chụp đem đi nghịch: đổi mã, giấy cũ hết dùng.
router.post('/pos/admin/tables/:id/qr-reset', ...manage, async (req, res) => {
  const tableId = id(req.params.id, 'id');
  await db.withTransaction(async (client) => {
    const table = await repo.resetToken(tableId, client);
    if (!table) throw new AppError(404, 'NOT_FOUND', 'Không có bàn này.');
    await activityRepo.add(client, req.user.id, 'settings', `Đổi mã QR của ${table.name}`, { entity: 'table', entityId: table.id });
  });
  send(res, { id: tableId });
});

module.exports = router;
