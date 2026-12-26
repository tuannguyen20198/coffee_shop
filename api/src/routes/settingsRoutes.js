// Cài đặt quán cơm (chỉ chủ quán): giờ mở cửa, nhận đơn online, ảnh QR ngân hàng.
const express = require('express');
const { can } = require('./identity');
const repo = require('../repositories/settingsRepository');
const { acceptingOnline } = require('../services/settingsService');
const db = require('../repositories/db');
const activityRepo = require('../repositories/activityRepository');
const { settingsChanges } = require('../services/activityService');
const { fail, object, text, money } = require('./posInput');

const router = express.Router();
const manage = can('settings');
const view = (s) => ({ ...s, accepting_online: acceptingOnline(s, new Date()) });

router.get('/pos/admin/settings', ...manage, async (req, res) => res.json({ data: view(await repo.get()) }));

router.put('/pos/admin/settings', ...manage, async (req, res) => {
  const b = object(req.body, ['open_time', 'close_time', 'online_mode', 'qr_image_url',
    'delivery_enabled', 'delivery_fee', 'free_delivery_from', 'loyalty_enabled'], 'body');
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
  // Ô giao hàng và tích điểm không gửi thì giữ nguyên.
  const delivery = {};
  if (b.delivery_enabled !== undefined) {
    if (typeof b.delivery_enabled !== 'boolean') fail('delivery_enabled', 'delivery_enabled phải là true hoặc false.');
    delivery.delivery_enabled = b.delivery_enabled;
  }
  if (b.delivery_fee !== undefined) delivery.delivery_fee = money(b.delivery_fee, 'delivery_fee');
  if (b.free_delivery_from !== undefined) {
    delivery.free_delivery_from = b.free_delivery_from === null ? null : money(b.free_delivery_from, 'free_delivery_from');
  }
  if (b.loyalty_enabled !== undefined) {
    if (typeof b.loyalty_enabled !== 'boolean') fail('loyalty_enabled', 'loyalty_enabled phải là true hoặc false.');
    delivery.loyalty_enabled = b.loyalty_enabled;
  }
  const saved = await db.withTransaction(async (client) => {
    const before = await repo.get(client);
    const after = await repo.save({ ...before, ...delivery, ...input }, client);
    for (const [i, message] of settingsChanges(before, after).entries()) {
      await activityRepo.add(client, req.user.id, 'settings', message, i === 0 ? { entity: 'settings', before, after } : {});
    }
    return after;
  });
  res.json({ data: view(saved) });
});

module.exports = router;
