// Chốt ca. Nhân viên mở và đóng ca; đếm "mù": chỉ chủ quán thấy số phải có khi ca còn mở.
const express = require('express');
const { requireUser, requireRole, can } = require('./identity');
const { AppError } = require('../errors');
const db = require('../repositories/db');
const repo = require('../repositories/shiftRepository');
const { object, money, optionalText } = require('./posInput');

const router = express.Router();
const send = (res, data, status = 200) => res.status(status).json({ data });

router.get('/pos/shift', ...can('shift'), async (req, res) => {
  const shift = await repo.current();
  if (!shift) return send(res, null);
  if (req.user.role !== 'owner') return send(res, shift);
  const flow = await repo.cashFlow(db, shift.id);
  return send(res, { ...shift, ...flow, expected_cash: shift.opening_cash + flow.cash_sales - flow.refunds });
});

router.post('/pos/shift/open', ...can('shift'), async (req, res) => {
  const openingCash = money(object(req.body, ['opening_cash'], 'body').opening_cash, 'opening_cash');
  try {
    await repo.open(req.user.id, openingCash);
  } catch (err) {
    if (err.code === '23505') throw new AppError(409, 'SHIFT_ALREADY_OPEN', 'Đang có ca mở rồi.');
    throw err;
  }
  send(res, await repo.current(), 201);
});

router.post('/pos/shift/close', ...can('shift'), async (req, res) => {
  const b = object(req.body, ['counted_cash', 'paid_out', 'note'], 'body');
  const counted = money(b.counted_cash, 'counted_cash');
  const paidOut = b.paid_out === undefined ? 0 : money(b.paid_out, 'paid_out');
  const note = optionalText(b.note, 'note');
  if (paidOut > 0 && !note) {
    throw new AppError(400, 'VALIDATION_FAILED', 'Có lấy tiền ra thì ghi rõ để làm gì.', { fields: { note: 'Cần ghi chú.' } });
  }
  const id = await db.withTransaction(async (client) => {
    await client.query("SELECT pg_advisory_xact_lock(hashtext('pos_shifts.close'))");
    const shift = await repo.current(client);
    if (!shift) throw new AppError(409, 'NO_OPEN_SHIFT', 'Chưa mở ca.');
    const flow = await repo.cashFlow(client, shift.id);
    const expected = shift.opening_cash + flow.cash_sales - flow.refunds - paidOut;
    await repo.close(client, shift.id, {
      userId: req.user.id, cashSales: flow.cash_sales, refunds: flow.refunds, paidOut, expected, counted, note,
    });
    return shift.id;
  });
  send(res, await repo.find(id));
});

router.get('/pos/admin/shifts', requireUser, requireRole('owner'), async (req, res) => send(res, await repo.recent()));

module.exports = router;
