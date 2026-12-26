// Ăn tại quán theo bàn. Nhân viên và chủ quán phục vụ; chỉ chủ quán thêm, đổi tên, ẩn bàn.
const express = require('express');
const { can, forbidden } = require('./identity');
const { allowed } = require('../services/permissions');
const db = require('../repositories/db');
const activityRepo = require('../repositories/activityRepository');
const service = require('../services/tableService');
const repo = require('../repositories/tableRepository');
const { parseItems } = require('./posRoutes');
const { fail, isInt, object, text, optionalText, money, id, debtor, reward } = require('./posInput');

const router = express.Router();
const serve = can('tables');
const manage = can('settings');
const send = (res, data, status = 200) => res.status(status).json({ data });
const tableId = (req) => id(req.params.id, 'id');

router.get('/pos/tables', ...serve, async (req, res) => send(res, await service.list()));

router.post('/pos/tables/:id/items', ...serve, async (req, res) => {
  const b = object(req.body, ['request_id', 'items'], 'body');
  send(res, await service.addItems(req.user.id, tableId(req), {
    requestId: text(b.request_id, 'request_id', 100), items: parseItems(b.items),
  }), 201);
});

router.patch('/pos/tables/:id/items/:itemId', ...serve, async (req, res) => {
  const { served } = object(req.body, ['served'], 'body');
  if (typeof served !== 'boolean') fail('served', 'served là true hoặc false.');
  send(res, await service.setServed(tableId(req), id(req.params.itemId, 'itemId'), served));
});

router.delete('/pos/tables/:id/items/:itemId', ...serve, async (req, res) =>
  send(res, await service.removeItem(
    { id: req.user.id, canRemoveServed: await allowed(req.user, 'remove_served') }, tableId(req), id(req.params.itemId, 'itemId'))));

router.post('/pos/tables/:id/move', ...serve, async (req, res) => {
  const b = object(req.body, ['to_table_id'], 'body');
  send(res, await service.move(tableId(req), id(b.to_table_id, 'to_table_id')));
});

router.post('/pos/tables/:id/merge', ...serve, async (req, res) => {
  const b = object(req.body, ['to_table_id'], 'body');
  send(res, await service.merge(req.user.id, tableId(req), id(b.to_table_id, 'to_table_id')));
});

// Phần khách trả riêng: [{ id dòng, quantity }]. Không gửi là cả bàn.
function selection(list) {
  if (list === undefined) return null;
  if (!Array.isArray(list) || !isInt(list.length, 1, 100)) fail('items', 'Chọn ít nhất một món.');
  const parsed = list.map((raw) => {
    object(raw, ['id', 'quantity'], 'items');
    if (!isInt(raw.quantity, 1, 100)) fail('items', 'Số lượng từ 1 đến 100.');
    return { id: id(raw.id, 'items'), quantity: raw.quantity };
  });
  if (new Set(parsed.map((i) => i.id)).size !== parsed.length) fail('items', 'Món bị lặp.');
  return parsed;
}

router.post('/pos/tables/:id/quote', ...serve, async (req, res) => {
  const b = object(req.body, ['discount_code', 'items', 'phone', 'redeem'], 'body');
  send(res, await service.quote(tableId(req), optionalText(b.discount_code, 'discount_code'), selection(b.items), reward(b)));
});

router.post('/pos/tables/:id/pay', ...serve, async (req, res) => {
  const b = object(req.body, ['payment_method', 'expected_total', 'cash_received', 'discount_code', 'items', 'request_id',
    'customer_name', 'phone', 'redeem'], 'body');
  if (!['cash', 'vietqr', 'debt'].includes(b.payment_method)) fail('payment_method', 'Thanh toán là cash, vietqr hoặc debt.');
  if (b.payment_method === 'debt' && !(await allowed(req.user, 'debt_sell'))) throw forbidden();
  send(res, await service.pay(req.user.id, tableId(req), {
    method: b.payment_method,
    expectedTotal: money(b.expected_total, 'expected_total'),
    cashReceived: b.payment_method === 'cash' ? money(b.cash_received, 'cash_received') : null,
    discountCode: optionalText(b.discount_code, 'discount_code'),
    selection: selection(b.items),
    requestId: b.items === undefined ? null : text(b.request_id, 'request_id', 100),
    debtor: b.payment_method === 'debt' ? debtor(b) : null,
    ...reward(b),
  }));
});

async function uniqueName(action) {
  try {
    return await action();
  } catch (err) {
    if (err.code === '23505') fail('name', 'Tên bàn này đã có.');
    throw err;
  }
}

const logTable = (userId, message, table, before = null) => activityRepo.add(db, userId, 'settings', message, {
  entity: 'table', entityId: table.id, before, after: table,
});

router.post('/pos/admin/tables', ...manage, async (req, res) => {
  const name = text(object(req.body, ['name'], 'body').name, 'name', 30);
  const table = await uniqueName(() => repo.insert(name));
  await logTable(req.user.id, `Thêm ${table.name}`, table);
  send(res, table, 201);
});

router.patch('/pos/admin/tables/:id', ...manage, async (req, res) => {
  const b = object(req.body, ['name', 'is_hidden'], 'body');
  if (b.is_hidden !== undefined && typeof b.is_hidden !== 'boolean') fail('is_hidden', 'is_hidden phải là true hoặc false.');
  const change = { name: b.name === undefined ? undefined : text(b.name, 'name', 30), is_hidden: b.is_hidden };
  const before = await repo.find(db, tableId(req));
  const table = await uniqueName(() => service.updateTable(tableId(req), change));
  await logTable(req.user.id, `Sửa ${table.name}`, table, before);
  send(res, table);
});

module.exports = router;
