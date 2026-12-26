// Chấm công: mỗi người tự vào ca, ra ca; chủ quán xem tổng giờ và sửa giờ sai.
const express = require('express');
const { requireUser, requireRole, staffOnly } = require('./identity');
const { AppError } = require('../errors');
const db = require('../repositories/db');
const repo = require('../repositories/attendanceRepository');
const activityRepo = require('../repositories/activityRepository');
const { fail, object, id, day, period } = require('./posInput');

const router = express.Router();
const ownerOnly = [requireUser, requireRole('owner')];

const mine = async (userId) => ({ open: (await repo.open(userId)) ?? null, today: await repo.today(userId) });

router.get('/pos/attendance', ...staffOnly, async (req, res) => res.json({ data: await mine(req.user.id) }));

router.post('/pos/attendance/in', ...staffOnly, async (req, res) => {
  await repo.clockIn(req.user.id);
  res.json({ data: await mine(req.user.id) });
});

router.post('/pos/attendance/out', ...staffOnly, async (req, res) => {
  await repo.clockOut(req.user.id);
  res.json({ data: await mine(req.user.id) });
});

// Gộp theo người: tổng phút và từng lượt.
router.get('/pos/admin/attendance', ...ownerOnly, async (req, res) => {
  const people = new Map();
  for (const { email, ...entry } of await repo.inPeriod(day(req.query.date), period(req.query.period))) {
    const p = people.get(email) ?? { email, minutes: 0, entries: [] };
    p.minutes += entry.minutes;
    p.entries.push(entry);
    people.set(email, p);
  }
  res.json({ data: [...people.values()] });
});

router.patch('/pos/admin/attendance/:id', ...ownerOnly, async (req, res) => {
  const b = object(req.body, ['time_in', 'time_out'], 'body');
  const time = (v, field) => {
    if (typeof v !== 'string' || !/^([01]\d|2[0-3]):[0-5]\d$/.test(v)) fail(field, 'Giờ phải có dạng HH:MM.');
    return v;
  };
  const timeIn = time(b.time_in, 'time_in');
  const timeOut = time(b.time_out, 'time_out');
  if (timeOut <= timeIn) fail('time_out', 'Giờ ra phải sau giờ vào.');
  const entryId = id(req.params.id, 'id');
  await db.withTransaction(async (client) => {
    const old = await repo.times(client, entryId);
    const fixed = await repo.fix(client, entryId, timeIn, timeOut);
    if (!fixed) throw new AppError(404, 'NOT_FOUND', 'Không tìm thấy.');
    await activityRepo.add(client, req.user.id, 'staff', `Sửa giờ công ngày ${fixed.day} của ${fixed.email}: ${timeIn}–${timeOut}`,
      { entity: 'attendance', entityId: entryId, before: old, after: { time_in: timeIn, time_out: timeOut } });
  });
  res.json({ data: { ok: true } });
});

module.exports = router;
