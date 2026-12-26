// Sổ nợ khách quen: xem ai còn nợ, thu nợ. Nhân viên và chủ quán.
const express = require('express');
const { can } = require('./identity');
const { AppError } = require('../errors');
const db = require('../repositories/db');
const repo = require('../repositories/debtRepository');
const orders = require('../repositories/posRepository');
const activityRepo = require('../repositories/activityRepository');
const { vnd } = require('../services/activityService');
const { fail, object, text, money, phone } = require('./posInput');

const router = express.Router();
const notFound = () => new AppError(404, 'NOT_FOUND', 'Số này không có trong sổ nợ.');

// Người bán nợ cũng cần xem danh sách để chọn đúng khách.
router.get('/pos/debts', ...can('debt_collect', 'debt_sell'), async (req, res) => res.json({ data: await repo.list() }));

async function detail(number) {
  const debtor = await repo.find(number);
  if (!debtor) throw notFound();
  return { ...debtor, entries: await repo.entries(number) };
}

router.get('/pos/debts/:phone', ...can('debt_collect'), async (req, res) => {
  res.json({ data: await detail(phone(req.params.phone)) });
});

router.post('/pos/debts/:phone/pay', ...can('debt_collect'), async (req, res) => {
  const b = object(req.body, ['request_id', 'amount', 'method'], 'body');
  const number = phone(req.params.phone);
  const requestId = text(b.request_id, 'request_id', 100);
  const amount = money(b.amount, 'amount');
  if (amount === 0) fail('amount', 'Số tiền trả phải lớn hơn 0.');
  if (!['cash', 'vietqr'].includes(b.method)) fail('method', 'Thanh toán là cash hoặc vietqr.');
  await db.withTransaction(async (client) => {
    await orders.lockOrderCodes(client); // xếp hàng với bán nợ và chốt ca
    if (await repo.findPayment(client, requestId)) return; // bấm lại khi mạng chậm
    const debtor = await repo.find(number, client);
    if (!debtor) throw notFound();
    if (amount > debtor.balance) {
      throw new AppError(409, 'DEBT_CHANGED', `Khách chỉ còn nợ ${vnd(debtor.balance)}.`, { balance: debtor.balance });
    }
    await repo.addPayment(client, { requestId, phone: number, amount, method: b.method, userId: req.user.id });
    const how = b.method === 'cash' ? 'tiền mặt' : 'chuyển khoản';
    await activityRepo.add(client, req.user.id, 'debt',
      `Thu nợ ${vnd(amount)} của ${debtor.name} (${how}), còn ${vnd(debtor.balance - amount)}`,
      { entity: 'debt', entityId: number, before: { balance: debtor.balance }, after: { balance: debtor.balance - amount } });
  });
  res.json({ data: await detail(number) });
});

module.exports = router;
