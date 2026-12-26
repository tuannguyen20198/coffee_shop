// Phía quán: gói đang dùng, thông báo từ nền tảng, yêu cầu hỗ trợ.
const express = require('express');
const { requireUser, staffOnly, can } = require('./identity');
const db = require('../repositories/db');
const { object, text } = require('./posInput');

const router = express.Router();
const send = (res, data, status = 200) => res.status(status).json({ data });
const list = async (sql, params) => (await db.query(sql, params)).rows;

router.get('/announcements', requireUser, async (req, res) => send(res,
  await list('SELECT id, message, created_at FROM announcements WHERE is_active ORDER BY id DESC LIMIT 20')));

// Đường dẫn không nằm dưới /pos để quán đang bị khóa vẫn gửi được.
router.get('/support', ...staffOnly, async (req, res) => send(res,
  await list('SELECT id, message, reply, status, created_at FROM support_requests ORDER BY id DESC LIMIT 50')));
router.post('/support', ...staffOnly, async (req, res) => {
  const message = text(object(req.body, ['message'], 'body').message, 'message', 1000);
  const [row] = await list('INSERT INTO support_requests (user_id, message) VALUES ($1, $2) RETURNING id, message, status', [req.user.id, message]);
  send(res, row, 201);
});

router.get('/pos/admin/subscription', ...can('settings'), async (req, res) => {
  const [shop] = await list(
    `SELECT plan, to_char(paid_until, 'YYYY-MM-DD') AS paid_until,
            plan <> 'free' AND paid_until < (now() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date AS expired
       FROM shops WHERE id = $1`, [db.currentShop().shopId]);
  send(res, {
    ...shop,
    expired: shop.expired === true,
    plans: await list('SELECT code, name, price, description FROM plans ORDER BY price NULLS LAST, code DESC'),
    payments: await list(
      `SELECT plan, months, amount, to_char(paid_until, 'YYYY-MM-DD') AS paid_until, created_at
         FROM subscription_payments ORDER BY id DESC LIMIT 20`),
  });
});

module.exports = router;
