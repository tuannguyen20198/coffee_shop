// Quản trị nền tảng (/admin/*): chỉ tài khoản Super Admin.
const express = require('express');
const { requireUser, forbidden } = require('./identity');
const repo = require('../repositories/adminRepository');
const { AppError } = require('../errors');
const { fail, isInt, object, text, optionalText, money, id } = require('./posInput');

const router = express.Router();
const admin = [requireUser, (req, res, next) => next(req.user.is_super_admin ? undefined : forbidden())];
const send = (res, data, status = 200) => res.status(status).json({ data });
const like = (req) => `%${String(req.query.q ?? '').slice(0, 60).replace(/[\\%_]/g, '\\$&')}%`;
const found = (row) => {
  if (!row) throw new AppError(404, 'NOT_FOUND', 'Không tìm thấy.');
  return row;
};

router.get('/admin/overview', ...admin, async (req, res) => send(res, await repo.overview()));
router.get('/admin/shops', ...admin, async (req, res) => send(res, await repo.shops(like(req))));
router.get('/admin/users', ...admin, async (req, res) => send(res, await repo.users(like(req))));
router.get('/admin/plans', ...admin, async (req, res) => send(res, await repo.plans()));
router.get('/admin/payments', ...admin, async (req, res) => send(res, await repo.payments()));
router.get('/admin/support', ...admin, async (req, res) => send(res, await repo.support()));
router.get('/admin/announcements', ...admin, async (req, res) => send(res, await repo.announcements()));
router.get('/admin/log', ...admin, async (req, res) => send(res, await repo.log()));

router.patch('/admin/shops/:id', ...admin, async (req, res) => {
  const { status } = object(req.body, ['status'], 'body');
  if (!['active', 'locked'].includes(status)) fail('status', 'Trạng thái là active hoặc locked.');
  const shopId = id(req.params.id, 'id');
  found(await repo.logged(req.user.id, async (c) => {
    const row = (await c.query('UPDATE shops SET status = $2 WHERE id = $1 RETURNING name', [shopId, status])).rows[0];
    return row && { row, message: `${status === 'locked' ? 'Khóa' : 'Mở'} quán ${row.name}` };
  }));
  send(res, await repo.shop(shopId));
});

// Đổi gói / gia hạn sau khi đã nhận tiền. Cùng gói còn hạn thì cộng tiếp, khác gói thì tính từ hôm nay.
router.post('/admin/shops/:id/subscription', ...admin, async (req, res) => {
  const b = object(req.body, ['plan', 'months', 'amount', 'note'], 'body');
  if (!['free', 'pro', 'business'].includes(b.plan)) fail('plan', 'Gói là free, pro hoặc business.');
  const paid = b.plan !== 'free';
  if (paid && !isInt(b.months, 1, 36)) fail('months', 'Số tháng từ 1 đến 36.');
  const amount = paid ? money(b.amount, 'amount') : 0;
  const note = optionalText(b.note, 'note');
  const shopId = id(req.params.id, 'id');
  found(await repo.logged(req.user.id, async (c) => {
    const shop = (await c.query('SELECT name, plan, paid_until FROM shops WHERE id = $1 FOR UPDATE', [shopId])).rows[0];
    if (!shop) return null;
    if (!paid) {
      await c.query("UPDATE shops SET plan = 'free', paid_until = NULL WHERE id = $1", [shopId]);
      return { row: shop, message: `Chuyển quán ${shop.name} về gói FREE` };
    }
    const until = (await c.query(
      `UPDATE shops SET plan = $2,
              paid_until = ((CASE WHEN plan = $2 AND paid_until >= ${repo.TODAY} THEN paid_until ELSE ${repo.TODAY} - 1 END)
                            + make_interval(months => $3))::date
        WHERE id = $1 RETURNING to_char(paid_until, 'YYYY-MM-DD') AS until`, [shopId, b.plan, b.months])).rows[0].until;
    await c.query(
      `INSERT INTO subscription_payments (shop_id, plan, months, amount, paid_until, note, created_by)
       VALUES ($1, $2, $3, $4, $5, $6, $7)`, [shopId, b.plan, b.months, amount, until, note, req.user.id]);
    return { row: shop, message: `Gia hạn ${b.plan.toUpperCase()} ${b.months} tháng cho ${shop.name}, thu ${amount} đồng, tới ${until}` };
  }));
  send(res, await repo.shop(shopId));
});

router.patch('/admin/users/:id', ...admin, async (req, res) => {
  const { blocked } = object(req.body, ['blocked'], 'body');
  if (typeof blocked !== 'boolean') fail('blocked', 'blocked phải là true hoặc false.');
  const userId = id(req.params.id, 'id');
  if (userId === req.user.id) fail('blocked', 'Không tự khóa tài khoản của mình.');
  found(await repo.logged(req.user.id, async (c) => {
    const row = (await c.query(
      `UPDATE users SET blocked_at = CASE WHEN $2 THEN now() END WHERE id = $1 AND deleted_at IS NULL AND NOT is_super_admin
       RETURNING id, email`, [userId, blocked])).rows[0];
    return row && { row, message: `${blocked ? 'Khóa' : 'Mở'} tài khoản ${row.email}` };
  }));
  send(res, { id: userId, blocked });
});

router.put('/admin/plans/:code', ...admin, async (req, res) => {
  const b = object(req.body, ['name', 'price', 'description'], 'body');
  const name = text(b.name, 'name', 40);
  const price = b.price === null || b.price === undefined ? null : money(b.price, 'price');
  const description = optionalText(b.description, 'description');
  const row = found(await repo.logged(req.user.id, async (c) => {
    const saved = (await c.query(
      `UPDATE plans SET name = $2, price = $3, description = $4, updated_at = now() WHERE code = $1
       RETURNING code, name, price, description`, [req.params.code, name, price, description])).rows[0];
    return saved && { row: saved, message: `Sửa gói ${saved.code}: giá ${price ?? 'chưa đặt'}` };
  }));
  send(res, row);
});

router.patch('/admin/support/:id', ...admin, async (req, res) => {
  const b = object(req.body, ['reply', 'status'], 'body');
  const reply = optionalText(b.reply, 'reply');
  if (!['open', 'closed'].includes(b.status)) fail('status', 'Trạng thái là open hoặc closed.');
  const requestId = id(req.params.id, 'id');
  found(await repo.logged(req.user.id, async (c) => {
    const row = (await c.query('UPDATE support_requests SET reply = $2, status = $3 WHERE id = $1 RETURNING id',
      [requestId, reply, b.status])).rows[0];
    return row && { row, message: `Trả lời yêu cầu hỗ trợ #${requestId}` };
  }));
  send(res, { id: requestId, reply, status: b.status });
});

router.post('/admin/announcements', ...admin, async (req, res) => {
  const message = text(object(req.body, ['message'], 'body').message, 'message', 500);
  const row = await repo.logged(req.user.id, async (c) => ({
    row: (await c.query('INSERT INTO announcements (message) VALUES ($1) RETURNING id, message, is_active', [message])).rows[0],
    message: 'Đăng thông báo',
  }));
  send(res, row, 201);
});

router.patch('/admin/announcements/:id', ...admin, async (req, res) => {
  const { is_active: active } = object(req.body, ['is_active'], 'body');
  if (typeof active !== 'boolean') fail('is_active', 'is_active phải là true hoặc false.');
  const announcementId = id(req.params.id, 'id');
  const row = found(await repo.logged(req.user.id, async (c) => {
    const saved = (await c.query('UPDATE announcements SET is_active = $2 WHERE id = $1 RETURNING id, message, is_active',
      [announcementId, active])).rows[0];
    return saved && { row: saved, message: `${active ? 'Hiện' : 'Ẩn'} thông báo #${announcementId}` };
  }));
  send(res, row);
});

module.exports = router;
