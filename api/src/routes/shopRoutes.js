// Đăng ký quán và hồ sơ quán.
const express = require('express');
const { requireUser, can } = require('./identity');
const db = require('../repositories/db');
const repo = require('../repositories/shopRepository');
const activityRepo = require('../repositories/activityRepository');
const signup = require('../services/signupService');
const { fail, object, text, optionalText, phone } = require('./posInput');

const router = express.Router();

// Người đã đăng nhập bằng email (mã 6 số) mở quán của mình.
router.post('/shops', requireUser, async (req, res) => {
  const b = object(req.body, ['shop_name', 'owner_name', 'phone', 'address', 'slug', 'plan'], 'body');
  const slug = optionalText(b.slug, 'slug');
  if (slug !== null && !(/^[a-z0-9]+(-[a-z0-9]+)*$/.test(slug) && slug.length <= 40)) {
    fail('slug', 'Đường dẫn chỉ gồm chữ thường không dấu, số và dấu gạch, tối đa 40 ký tự.');
  }
  const plan = b.plan ?? 'free';
  // Tự đăng ký chỉ được gói miễn phí; gói trả phí do bên quản lý nền tảng bật sau khi thu tiền.
  if (plan !== 'free') fail('plan', 'Đăng ký mới dùng gói miễn phí. Gói trả phí sẽ mở sau.');
  res.status(201).json({
    data: await signup.register(req.user.id, {
      shopName: text(b.shop_name, 'shop_name', 80),
      ownerName: text(b.owner_name, 'owner_name', 60),
      phone: phone(b.phone),
      address: text(b.address, 'address', 200),
      slug, plan,
    }),
  });
});

// Tên, logo, màu của quán cho trang đặt món (không cần đăng nhập, không trả thông tin chủ quán).
router.get('/shop/info', async (req, res) => {
  const { owner_name: owner, plan, ...info } = await repo.profile(db.currentShop().shopId);
  res.json({ data: info });
});

router.get('/pos/admin/shop', ...can('settings'), async (req, res) => {
  res.json({ data: await repo.profile(db.currentShop().shopId) });
});

// Đường dẫn và gói không đổi ở đây (link đã gửi khách; gói do bên quản lý nền tảng).
router.put('/pos/admin/shop', ...can('settings'), async (req, res) => {
  const b = object(req.body, ['name', 'address', 'phone', 'logo_url', 'color'], 'body');
  const input = {
    name: text(b.name, 'name', 80),
    address: optionalText(b.address, 'address'),
    phone: optionalText(b.phone, 'phone'),
    logo_url: optionalText(b.logo_url, 'logo_url'),
    color: optionalText(b.color, 'color'),
  };
  if (input.logo_url !== null && !input.logo_url.startsWith('https://')) fail('logo_url', 'Địa chỉ logo phải bắt đầu bằng https://.');
  if (input.color !== null && !/^#[0-9A-Fa-f]{6}$/.test(input.color)) fail('color', 'Màu có dạng #RRGGBB.');
  const shopId = db.currentShop().shopId;
  const saved = await db.withTransaction(async (client) => {
    const before = await repo.profile(shopId, client);
    const after = await repo.updateProfile(client, shopId, input);
    await activityRepo.add(client, req.user.id, 'settings', 'Sửa hồ sơ quán', { entity: 'shop', entityId: shopId, before, after });
    return after;
  });
  res.json({ data: saved });
});

module.exports = router;
