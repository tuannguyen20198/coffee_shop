// Khu vực giao hàng (chỉ chủ quán). Khu không xóa hẳn: ẩn đi thì khách không chọn được nữa.
const express = require('express');
const { requireUser, requireRole } = require('./identity');
const { AppError } = require('../errors');
const db = require('../repositories/db');
const repo = require('../repositories/zoneRepository');
const activityRepo = require('../repositories/activityRepository');
const { vnd } = require('../services/activityService');
const { fail, object, text, money, id } = require('./posInput');

const router = express.Router();
const ownerOnly = [requireUser, requireRole('owner')];

// Ghi khu và nhật ký trong cùng giao dịch.
async function save(res, status, userId, work) {
  try {
    const row = await db.withTransaction(async (client) => {
      const zone = await work(client);
      if (zone) {
        await activityRepo.add(client, userId, 'settings',
          `Khu giao ${zone.name}: phí ${vnd(zone.fee)}${zone.is_hidden ? ', đã ẩn' : ''}`);
      }
      return zone;
    });
    if (!row) throw new AppError(404, 'NOT_FOUND', 'Không tìm thấy.');
    res.status(status).json({ data: row });
  } catch (err) {
    if (err.code === '23505') fail('name', 'Tên khu này đã có.');
    throw err;
  }
}

router.get('/pos/admin/zones', ...ownerOnly, async (req, res) => res.json({ data: await repo.list() }));

router.post('/pos/admin/zones', ...ownerOnly, async (req, res) => {
  const b = object(req.body, ['name', 'fee'], 'body');
  const zone = { name: text(b.name, 'name', 60), fee: money(b.fee, 'fee') };
  await save(res, 201, req.user.id, (client) => repo.insert(client, zone));
});

router.patch('/pos/admin/zones/:id', ...ownerOnly, async (req, res) => {
  const b = object(req.body, ['name', 'fee', 'is_hidden'], 'body');
  if (b.is_hidden !== undefined && typeof b.is_hidden !== 'boolean') fail('is_hidden', 'is_hidden phải là true hoặc false.');
  const change = {
    name: b.name === undefined ? undefined : text(b.name, 'name', 60),
    fee: b.fee === undefined ? undefined : money(b.fee, 'fee'),
    is_hidden: b.is_hidden,
  };
  const zoneId = id(req.params.id, 'id');
  await save(res, 200, req.user.id, (client) => repo.update(client, zoneId, change));
});

module.exports = router;
