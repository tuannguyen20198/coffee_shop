// Cài đặt quán cơm (chỉ chủ quán): giờ mở cửa, nhận đơn online, ảnh QR ngân hàng.
const express = require('express');
const { requireUser, requireRole } = require('./identity');
const repo = require('../repositories/settingsRepository');
const { acceptingOnline } = require('../services/settingsService');
const db = require('../repositories/db');
const activityRepo = require('../repositories/activityRepository');
const { settingsChanges } = require('../services/activityService');
const { fail, object, text } = require('./posInput');

const router = express.Router();
const ownerOnly = [requireUser, requireRole('owner')];
const view = (s) => ({ ...s, accepting_online: acceptingOnline(s, new Date()) });

router.get('/pos/admin/settings', ...ownerOnly, async (req, res) => res.json({ data: view(await repo.get()) }));

router.put('/pos/admin/settings', ...ownerOnly, async (req, res) => {
  const b = object(req.body, ['open_time', 'close_time', 'online_mode', 'qr_image_url'], 'body');
  const time = (v, field) => {
    if (typeof v !== 'string' || !/^([01]\d|2[0-3]):[0-5]\d$/.test(v)) fail(field, 'Giờ phải có dạng HH:MM.');
    return v;
  };
  const input = {
    open_time: time(b.open_time, 'open_time'),
    close_time: time(b.close_time, 'close_time'),
    online_mode: b.online_mode,
    qr_image_url: b.qr_image_url ? text(b.qr_image_url, 'qr_image_url', 2000) : null,
  };
  if (input.open_time >= input.close_time) fail('close_time', 'Giờ đóng cửa phải sau giờ mở cửa.');
  if (!['auto', 'open', 'closed'].includes(input.online_mode)) fail('online_mode', 'Chế độ là auto, open hoặc closed.');
  if (input.qr_image_url && !input.qr_image_url.startsWith('https://')) {
    fail('qr_image_url', 'Địa chỉ ảnh QR phải bắt đầu bằng https://.');
  }
  const saved = await db.withTransaction(async (client) => {
    const before = await repo.get(client);
    const after = await repo.save(input, client);
    for (const message of settingsChanges(before, after)) await activityRepo.add(client, req.user.id, 'settings', message);
    return after;
  });
  res.json({ data: view(saved) });
});

module.exports = router;
