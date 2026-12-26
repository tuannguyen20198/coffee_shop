// API bán tại quầy (/pos/*). Bán hàng: nhân viên và chủ quán. Sửa giá, hủy đơn, báo cáo: chỉ chủ quán.
const express = require('express');
const { requireUser, requireRole, staffOnly, can, forbidden } = require('./identity');
const permissions = require('../services/permissions');
const permissionRepo = require('../repositories/permissionRepository');
const { alerts } = require('../repositories/alertRepository');
const { AppError } = require('../errors');
const repo = require('../repositories/posRepository');
const shops = require('../repositories/shopRepository');
const posService = require('../services/posService');
const settings = require('../repositories/settingsRepository');
const db = require('../repositories/db');
const activityRepo = require('../repositories/activityRepository');
const activity = require('../services/activityService');

const { fail, isInt, object, text, optionalText, money, id, phone, debtor, day, period, reward } = require('./posInput');
const loyalty = require('../services/loyaltyService');

const router = express.Router();
const ownerOnly = [requireUser, requireRole('owner')];

function parseOrder(body) {
  object(body, ['request_id', 'items', 'cash_received', 'transfer_amount', 'note', 'payment_method', 'discount_code',
    'customer_name', 'phone', 'redeem'], 'body');
  const method = body.payment_method ?? 'cash';
  if (!['cash', 'vietqr', 'debt'].includes(method)) fail('payment_method', 'Thanh toán là cash, vietqr hoặc debt.');
  // vietqr: khách chuyển khoản, người bán tự kiểm tiền đã vào rồi mới ghi đơn (chưa nối ngân hàng).
  const transfer = method === 'vietqr';
  return {
    paymentMethod: method,
    transferAmount: transfer ? money(body.transfer_amount, 'transfer_amount') : null,
    requestId: text(body.request_id, 'request_id', 100),
    items: parseItems(body.items),
    cashReceived: method === 'cash' ? money(body.cash_received, 'cash_received') : null,
    debtor: method === 'debt' ? debtor(body) : null,
    ...reward(body),
    note: optionalText(body.note, 'note'),
    discountCode: optionalText(body.discount_code, 'discount_code'),
  };
}

function parseItems(list) {
  if (!Array.isArray(list) || !isInt(list.length, 1, 100)) fail('items', 'Giỏ cần từ 1 đến 100 dòng.');
  return list.map((raw) => {
    object(raw, ['product_id', 'quantity', 'toppings', 'note'], 'items');
    if (!isInt(raw.quantity, 1, 100)) fail('quantity', 'Số lượng từ 1 đến 100.');
    const toppings = raw.toppings ?? [];
    if (!Array.isArray(toppings) || toppings.length > 20) fail('toppings', 'Topping không đúng dạng.');
    const parsed = toppings.map((t) => {
      object(t, ['id', 'quantity'], 'toppings');
      if (!isInt(t.quantity, 1, 20)) fail('toppings', 'Số lượng topping từ 1 đến 20.');
      return { id: id(t.id, 'toppings'), quantity: t.quantity };
    });
    if (new Set(parsed.map((t) => t.id)).size !== parsed.length) fail('toppings', 'Topping bị lặp.');
    return { product_id: id(raw.product_id, 'product_id'), quantity: raw.quantity, toppings: parsed, note: optionalText(raw.note, 'note') };
  });
}

function parseDiscount(body) {
  object(body, ['code', 'discount_type', 'discount_value', 'product_id', 'min_total', 'starts_on', 'ends_on', 'from_time', 'to_time', 'max_uses'], 'body');
  const code = text(body.code, 'code', 20).toUpperCase();
  if (!/^[A-Z0-9]+$/.test(code)) fail('code', 'Mã chỉ gồm chữ không dấu và số.');
  if (!['amount', 'percent'].includes(body.discount_type)) fail('discount_type', 'Loại giảm là amount hoặc percent.');
  if (!isInt(body.discount_value, 1, body.discount_type === 'percent' ? 100 : 100_000_000)) {
    fail('discount_value', 'Mức giảm không hợp lệ (phần trăm từ 1 đến 100).');
  }
  const time = (v, field) => {
    if (v === undefined || v === null || v === '') return null;
    if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(v)) fail(field, 'Giờ phải có dạng HH:MM.');
    return v;
  };
  const from_time = time(body.from_time, 'from_time');
  const to_time = time(body.to_time, 'to_time');
  if ((from_time === null) !== (to_time === null) || (from_time && from_time >= to_time)) {
    fail('to_time', 'Khung giờ cần đủ giờ bắt đầu và giờ kết thúc sau nó.');
  }
  const starts_on = day(body.starts_on);
  const ends_on = day(body.ends_on);
  if (ends_on < starts_on) fail('ends_on', 'Ngày kết thúc phải từ ngày bắt đầu trở đi.');
  if (body.max_uses !== undefined && body.max_uses !== null && !isInt(body.max_uses, 1, 1_000_000)) {
    fail('max_uses', 'Số lượt phải từ 1.');
  }
  return {
    code, discount_type: body.discount_type, discount_value: body.discount_value,
    product_id: body.product_id === undefined || body.product_id === null ? null : id(body.product_id, 'product_id'),
    min_total: body.min_total === undefined ? 0 : money(body.min_total, 'min_total'),
    starts_on, ends_on, from_time, to_time, max_uses: body.max_uses ?? null,
  };
}

router.get('/pos/menu', ...staffOnly, async (req, res) => {
  const s = await settings.get();
  const shop = await shops.profile(db.currentShop().shopId);
  res.json({ data: { shop: { name: shop.name, slug: shop.slug }, super_admin: req.user.is_super_admin, ...(await repo.menu()), permissions: await permissions.permissionsOf(req.user), qr_image_url: s.qr_image_url, loyalty: { enabled: s.loyalty_enabled, needed: loyalty.NEEDED } } });
});

router.post('/pos/orders', ...can('sell'), async (req, res) => {
  const input = parseOrder(req.body);
  if (input.paymentMethod === 'debt' && !(await permissions.allowed(req.user, 'debt_sell'))) throw forbidden();
  const { order, created } = await posService.createOrder(req.user.id, input);
  res.status(created ? 201 : 200).json({ data: order });
});

// Xem trước tổng tiền sau giảm, không tạo đơn.
router.post('/pos/quote', ...can('sell'), async (req, res) => {
  const body = object(req.body, ['items', 'discount_code', 'phone', 'redeem'], 'body');
  res.json({
    data: await posService.quote({
      items: parseItems(body.items), discountCode: optionalText(body.discount_code, 'discount_code'), ...reward(body),
    }),
  });
});

// Xem điểm của khách. POST để số điện thoại không nằm trên địa chỉ.
router.post('/pos/loyalty', ...staffOnly, async (req, res) => {
  res.json({ data: await loyalty.lookup(phone(object(req.body, ['phone'], 'body').phone)) });
});

router.get('/pos/orders', ...staffOnly, async (req, res) => {
  res.json({ data: await posService.listOrders(day(req.query.date)) });
});

router.get('/pos/orders/search', ...staffOnly, async (req, res) => {
  const q = text(req.query.q, 'q', 60);
  if (q.length < 3) fail('q', 'Gõ ít nhất 3 ký tự.');
  res.json({ data: await posService.searchOrders(q) });
});

router.post('/pos/orders/:code/cancel', ...can('cancel_order'), async (req, res) => {
  const reason = text(object(req.body, ['reason'], 'body').reason, 'reason');
  res.json({ data: await posService.cancelOrder(req.user.id, req.params.code, reason) });
});

router.get('/pos/reports/day', ...can('reports'), async (req, res) => {
  const report = await posService.dayReport(day(req.query.date), period(req.query.period));
  res.json({ data: { ...report, alerts: await alerts() } });
});

// Thành phần combo: [{ product_id, quantity }].
function comboItems(list) {
  if (!Array.isArray(list) || list.length > 10) fail('combo_items', 'Combo có tối đa 10 món.');
  const parsed = list.map((raw) => {
    object(raw, ['product_id', 'quantity'], 'combo_items');
    if (!isInt(raw.quantity, 1, 20)) fail('combo_items', 'Số lượng mỗi món từ 1 đến 20.');
    return { product_id: id(raw.product_id, 'combo_items'), quantity: raw.quantity };
  });
  if (new Set(parsed.map((i) => i.product_id)).size !== parsed.length) fail('combo_items', 'Món trong combo bị lặp.');
  return parsed;
}

// Ghi thành phần combo sau khi ghi món, trong cùng giao dịch.
async function saveCombo(client, row, items) {
  if (!row || items === undefined) return row;
  const comboId = Number(row.id);
  if (items.some((i) => i.product_id === comboId)) fail('combo_items', 'Combo không chứa chính nó.');
  try {
    if (!(await repo.setComboItems(client, comboId, items))) fail('combo_items', 'Combo không được chứa combo khác.');
  } catch (err) {
    if (err.code === '23503') fail('combo_items', 'Có món không tồn tại.');
    throw err;
  }
  return { ...row, combo_items: items };
}

// Đọc các ô của món / topping; create = true thì bắt buộc tên và giá.
function fields(body, allowed, create) {
  object(body, allowed, 'body');
  const out = {};
  if (create || body.name !== undefined) out.name = text(body.name, 'name', 120);
  if (create || body.price !== undefined) out.price = money(body.price, 'price');
  if (body.category_id !== undefined) out.category_id = id(body.category_id, 'category_id');
  if (body.image_url !== undefined) {
    out.image_url = text(body.image_url, 'image_url', 2000);
    if (!/^https?:\/\//.test(out.image_url)) fail('image_url', 'Địa chỉ ảnh phải bắt đầu bằng http:// hoặc https://.');
  }
  if (body.is_hidden !== undefined) {
    if (typeof body.is_hidden !== 'boolean') fail('is_hidden', 'is_hidden phải là true hoặc false.');
    out.is_hidden = body.is_hidden;
  }
  if (body.daily_limit !== undefined) {
    if (body.daily_limit !== null && !isInt(body.daily_limit, 0, 10_000)) fail('daily_limit', 'Số suất từ 0 đến 10000.');
    out.daily_limit = body.daily_limit;
  }
  if (body.earns_point !== undefined) {
    if (typeof body.earns_point !== 'boolean') fail('earns_point', 'earns_point phải là true hoặc false.');
    out.earns_point = body.earns_point;
  }
  if (body.combo_items !== undefined) out.combo_items = comboItems(body.combo_items);
  return out;
}

// Làm thay đổi và ghi nhật ký trong cùng một giao dịch: không có thay đổi nào thiếu dấu vết.
// describe(row, before) trả các dòng nhật ký { kind, message }.
const logged = (userId, work, describe, before) => db.withTransaction(async (client) => {
  const old = before ? await before(client) : undefined;
  const row = await work(client);
  if (row) {
    for (const e of describe(row, old)) await activityRepo.add(client, userId, e.kind, e.message, e);
  }
  return row;
});
const added = (label, entity) => (row) => [
  { kind: 'menu', message: activity.itemAdded(label, row), entity, entityId: row.id, after: row },
];
// Gắn dữ liệu trước / sau vào dòng đầu; các dòng sau cùng một lần sửa không lặp lại.
const audited = (entries, detail) => entries.map((e, i) => (i === 0 ? { ...e, ...detail } : e));
const menuCan = can('menu');

// Lỗi trùng tên / nhóm không có từ database → câu tiếng Việt.
async function save(res, status, action) {
  try {
    const row = await action();
    if (!row) throw new AppError(404, 'NOT_FOUND', 'Không tìm thấy.');
    res.status(status).json({ data: row });
  } catch (err) {
    if (err.code === '23503') fail('category_id', 'Không có nhóm món này.');
    if (err.code === '23505') fail('name', 'Tên này đã có.');
    throw err;
  }
}

const categoryLog = (message, detail) => ({ kind: 'menu', message, entity: 'category', ...detail });
router.post('/pos/admin/categories', ...menuCan, async (req, res) => {
  const name = text(object(req.body, ['name'], 'body').name, 'name', 60);
  await save(res, 201, () => logged(req.user.id, (c) => repo.insertCategory(name, c),
    (row) => [categoryLog(`Thêm nhóm món ${row.name}`, { entityId: row.id, after: row })]));
});
router.patch('/pos/admin/categories/:id', ...menuCan, async (req, res) => {
  const name = text(object(req.body, ['name'], 'body').name, 'name', 60);
  const categoryId = id(req.params.id, 'id');
  await save(res, 200, () => logged(req.user.id, (c) => repo.renameCategory(categoryId, name, c),
    (row, old) => [categoryLog(`Đổi tên nhóm "${old.name}" → "${row.name}"`, { entityId: row.id, before: old, after: row })],
    (c) => repo.lockCategory(c, categoryId)));
});
// Chỉ xóa được nhóm trống: món không xóa hẳn (đơn cũ còn trỏ tới) nên nhóm có món phải giữ.
router.delete('/pos/admin/categories/:id', ...menuCan, async (req, res) => {
  const categoryId = id(req.params.id, 'id');
  try {
    const row = await logged(req.user.id, (c) => repo.deleteCategory(categoryId, c),
      (deleted) => [categoryLog(`Xóa nhóm món ${deleted.name}`, { entityId: deleted.id, before: deleted })]);
    if (!row) throw new AppError(404, 'NOT_FOUND', 'Không tìm thấy.');
    res.json({ data: row });
  } catch (err) {
    // 23001 / 23503: khóa ngoại products.category_id (ON DELETE RESTRICT) chặn.
    if (err.code === '23001' || err.code === '23503') {
      throw new AppError(409, 'CATEGORY_NOT_EMPTY', 'Nhóm còn món. Chuyển món sang nhóm khác trước.');
    }
    throw err;
  }
});
router.post('/pos/admin/products', ...menuCan, async (req, res) => {
  const input = fields(req.body, ['category_id', 'name', 'price', 'image_url', 'daily_limit', 'earns_point', 'combo_items'], true);
  if (!input.category_id) fail('category_id', 'Chọn nhóm món.');
  await save(res, 201, () => logged(req.user.id, async (c) => saveCombo(c, await repo.insertProduct(input, c), input.combo_items),
    added('món', 'product')));
});
router.patch('/pos/admin/products/:id', ...menuCan, async (req, res) => {
  const input = fields(req.body, ['category_id', 'name', 'price', 'image_url', 'is_hidden', 'daily_limit', 'earns_point', 'combo_items'], false);
  const productId = id(req.params.id, 'id');
  await save(res, 200, () => logged(req.user.id,
    async (c) => {
      const row = await saveCombo(c, await repo.updateProduct(productId, input, c), input.combo_items);
      return row && { ...row, combo_items: await repo.comboSummary(c, productId) };
    },
    (row, old) => {
      const comboChanged = input.combo_items !== undefined && old.combo_items.join() !== row.combo_items.join();
      return audited([
        ...activity.itemChanges('món', old, row),
        ...(comboChanged ? [{ kind: 'menu', message: `Sửa thành phần combo ${row.name}` }] : []),
      ], { entity: 'product', entityId: productId, before: old, after: row });
    },
    async (c) => ({ ...(await repo.lockProduct(c, productId)), combo_items: await repo.comboSummary(c, productId) })));
});
router.post('/pos/admin/toppings', ...menuCan, async (req, res) => {
  const input = fields(req.body, ['name', 'price'], true);
  await save(res, 201, () => logged(req.user.id, (c) => repo.insertTopping(input, c), added('topping', 'topping')));
});
router.patch('/pos/admin/toppings/:id', ...menuCan, async (req, res) => {
  const input = fields(req.body, ['name', 'price', 'is_hidden'], false);
  const toppingId = id(req.params.id, 'id');
  await save(res, 200, () => logged(req.user.id, (c) => repo.updateTopping(toppingId, input, c),
    (row, old) => audited(activity.itemChanges('topping', old, row), { entity: 'topping', entityId: toppingId, before: old, after: row }),
    (c) => repo.lockTopping(c, toppingId)));
});

// Báo hết món trong ngày: nhân viên đứng quầy cũng làm được.
router.post('/pos/products/:id/sold-out', ...can('sell'), async (req, res) => {
  const { sold_out: soldOut } = object(req.body, ['sold_out'], 'body');
  if (typeof soldOut !== 'boolean') fail('sold_out', 'sold_out phải là true hoặc false.');
  const productId = id(req.params.id, 'id');
  await save(res, 200, () => logged(req.user.id, (c) => repo.setSoldOut(c, productId, soldOut),
    (p, old) => [{
      kind: 'menu', message: soldOut ? `Báo hết món ${p.name} (hôm nay)` : `Bán lại món ${p.name}`,
      entity: 'product', entityId: productId, before: { sold_out: old.sold_out }, after: { sold_out: soldOut },
    }], (c) => repo.lockProduct(c, productId)));
});

function idList(body) {
  const { ids } = object(body, ['ids'], 'body');
  if (!Array.isArray(ids) || !isInt(ids.length, 1, 500)) fail('ids', 'Cần danh sách mã.');
  const parsed = ids.map((v) => id(v, 'ids'));
  if (new Set(parsed).size !== parsed.length) fail('ids', 'Mã bị lặp.');
  return parsed;
}
router.put('/pos/admin/products/order', ...menuCan, async (req, res) => {
  await repo.reorderProducts(idList(req.body));
  await activityRepo.add(db, req.user.id, 'menu', 'Đổi thứ tự món');
  res.json({ data: { ok: true } });
});
router.put('/pos/admin/categories/order', ...menuCan, async (req, res) => {
  await repo.reorderCategories(idList(req.body));
  await activityRepo.add(db, req.user.id, 'menu', 'Đổi thứ tự nhóm món');
  res.json({ data: { ok: true } });
});

router.get('/pos/admin/discounts', ...menuCan, async (req, res) => res.json({ data: await repo.listDiscounts() }));
router.post('/pos/admin/discounts', ...menuCan, async (req, res) => {
  const input = parseDiscount(req.body);
  try {
    const row = await logged(req.user.id, (c) => repo.insertDiscount(input, c),
      (d) => [{ kind: 'discount', message: activity.discountAdded(d), entity: 'discount', entityId: d.id, after: d }]);
    res.status(201).json({ data: row });
  } catch (err) {
    if (err.code === '23505') fail('code', 'Mã này đã có.');
    if (err.code === '23503') fail('product_id', 'Không có món này.');
    throw err;
  }
});
router.patch('/pos/admin/discounts/:id', ...menuCan, async (req, res) => {
  const { is_active } = object(req.body, ['is_active'], 'body');
  if (typeof is_active !== 'boolean') fail('is_active', 'is_active phải là true hoặc false.');
  const discountId = id(req.params.id, 'id');
  await save(res, 200, () => logged(req.user.id, (c) => repo.setDiscountActive(discountId, is_active, c),
    (d, old) => [{
      kind: 'discount', message: `${d.is_active ? 'Bật' : 'Tắt'} mã giảm giá ${d.code}`,
      entity: 'discount', entityId: discountId, before: old, after: d,
    }], (c) => repo.lockDiscount(c, discountId)));
});

// Nhân viên và quyền: chỉ chủ quán, không cấp quyền này cho ai.
const staffView = async (u) => ({ ...u, permissions: await permissions.permissionsOf(u) });
const labels = (keys) => permissions.KEYS.filter((k) => keys.includes(k)).map(permissions.label);

router.get('/pos/admin/permissions', ...ownerOnly, (req, res) => res.json({ data: permissions.PERMISSIONS }));
router.get('/pos/admin/staff', ...ownerOnly, async (req, res) =>
  res.json({ data: await Promise.all((await repo.listStaff()).map(staffView)) }));
router.post('/pos/admin/staff', ...ownerOnly, async (req, res) => {
  const email = text(object(req.body, ['email'], 'body').email, 'email', 200).toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) fail('email', 'Email không đúng định dạng.');
  const row = await logged(req.user.id, async (c) => {
    const role = await repo.roleOf(c, email);
    const user = await repo.addStaff(email, c);
    if (!user) return user;
    // Đang là nhân viên rồi thì giữ nguyên quyền đã chỉnh.
    if (role !== 'staff') await permissionRepo.replace(c, user.id, permissions.NEW_STAFF);
    return { ...user, previous: role ?? null, permissions: await permissionRepo.list(user.id, c) };
  }, (u) => [{
    kind: 'staff', message: `Cấp quyền nhân viên cho ${u.email}`, entity: 'staff', entityId: u.id,
    before: u.previous && { role: u.previous }, after: { role: 'staff', permissions: labels(u.permissions) },
  }]);
  if (!row) fail('email', 'Đây là tài khoản chủ quán.');
  res.status(201).json({ data: { id: row.id, email: row.email, role: row.role, permissions: row.permissions } });
});
router.put('/pos/admin/staff/:id/permissions', ...ownerOnly, async (req, res) => {
  const list = object(req.body, ['permissions'], 'body').permissions;
  if (!Array.isArray(list) || list.some((p) => !permissions.KEYS.includes(p)) || new Set(list).size !== list.length) {
    fail('permissions', 'Danh sách quyền không đúng.');
  }
  const staffId = id(req.params.id, 'id');
  await save(res, 200, () => logged(req.user.id,
    async (c) => {
      const user = await repo.lockStaff(c, staffId);
      if (!user) return user;
      await permissionRepo.replace(c, staffId, list);
      return { ...user, permissions: list };
    },
    (u, old) => [{
      kind: 'staff', message: `Đổi quyền của ${u.email}`, entity: 'staff', entityId: u.id,
      before: { permissions: labels(old) }, after: { permissions: labels(u.permissions) },
    }],
    (c) => permissionRepo.list(staffId, c)));
});
// Thu quyền nhân viên: có hiệu lực ngay, vì vai trò được đọc lại từ database ở mỗi lần gọi.
router.delete('/pos/admin/staff/:id', ...ownerOnly, async (req, res) => {
  const staffId = id(req.params.id, 'id');
  await save(res, 200, () => logged(req.user.id,
    async (c) => {
      const user = await repo.removeStaff(staffId, c);
      if (user) await permissionRepo.replace(c, staffId, []);
      return user;
    },
    (u, old) => [{
      kind: 'staff', message: `Thu quyền nhân viên của ${u.email}`, entity: 'staff', entityId: u.id,
      before: { role: 'staff', permissions: labels(old) }, after: { role: 'customer' },
    }],
    (c) => permissionRepo.list(staffId, c)));
});

module.exports = router;
module.exports.parseItems = parseItems;
