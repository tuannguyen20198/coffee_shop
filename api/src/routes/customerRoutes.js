// Danh sách khách hàng (cần quyền: có số điện thoại và tiền mua của khách).
const express = require('express');
const { can } = require('./identity');
const repo = require('../repositories/customerRepository');
const loyalty = require('../repositories/loyaltyRepository');
const db = require('../repositories/db');
const activityRepo = require('../repositories/activityRepository');
const { AppError } = require('../errors');
const { fail, object, text, optionalText, phone } = require('./posInput');

const router = express.Router();

router.get('/pos/admin/customers', ...can('customers'), async (req, res) => {
  const q = req.query.q === undefined || req.query.q === '' ? '' : text(req.query.q, 'q', 60);
  const sort = req.query.sort ?? 'recent';
  if (!['recent', 'spent', 'debt'].includes(sort)) fail('sort', 'Sắp xếp theo recent, spent hoặc debt.');
  const customers = await repo.list(q, sort);
  // Điểm tính bằng đúng công thức lúc đổi điểm, để hai nơi không lệch nhau.
  const points = await loyalty.balances(customers.map((c) => c.phone));
  res.json({ data: customers.map((c) => ({ ...c, points: points.get(c.phone) ?? 0 })) });
});

// Đặt tên và ghi chú (ô trống là bỏ, tên lại lấy theo đơn).
router.put('/pos/admin/customers/:phone', ...can('customers'), async (req, res) => {
  const b = object(req.body, ['name', 'note'], 'body');
  const number = phone(req.params.phone);
  const input = { name: optionalText(b.name, 'name'), note: optionalText(b.note, 'note') };
  await db.withTransaction(async (client) => {
    if (!(await repo.exists(client, number))) throw new AppError(404, 'NOT_FOUND', 'Số này chưa có đơn nào.');
    const before = await repo.profile(client, number);
    await repo.saveProfile(client, number, input);
    await activityRepo.add(client, req.user.id, 'customer', `Sửa thông tin khách ${number}`, {
      entity: 'customer', entityId: number, before: before ?? { name: null, note: null }, after: input,
    });
  });
  res.json({ data: { phone: number, ...input } });
});

module.exports = router;
