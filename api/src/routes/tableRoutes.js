// Ăn tại quán theo bàn. Nhân viên và chủ quán phục vụ; chỉ chủ quán thêm, đổi tên, ẩn bàn.
const express = require('express');
const { requireUser, requireRole, staffOnly } = require('./identity');
const service = require('../services/tableService');
const repo = require('../repositories/tableRepository');
const { parseItems } = require('./posRoutes');
const { fail, isInt, object, text, optionalText, money, id, debtor, reward } = require('./posInput');

const router = express.Router();
const ownerOnly = [requireUser, requireRole('owner')];
const send = (res, data, status = 200) => res.status(status).json({ data });
const tableId = (req) => id(req.params.id, 'id');

router.get('/pos/tables', ...staffOnly, async (req, res) => send(res, await service.list()));

router.post('/pos/tables/:id/items', ...staffOnly, async (req, res) => {
  const b = object(req.body, ['request_id', 'items'], 'body');
  send(res, await service.addItems(req.user.id, tableId(req), {
    requestId: text(b.request_id, 'request_id', 100), items: parseItems(b.items),
  }), 201);
});

router.patch('/pos/tables/:id/items/:itemId', ...staffOnly, async (req, res) => {
  const { served } = object(req.body, ['served'], 'body');
  if (typeof served !== 'boolean') fail('served', 'served là true hoặc false.');
  send(res, await service.setServed(tableId(req), id(req.params.itemId, 'itemId'), served));
});

router.delete('/pos/tables/:id/items/:itemId', ...staffOnly, async (req, res) =>
  send(res, await service.removeItem(req.user, tableId(req), id(req.params.itemId, 'itemId'))));

router.post('/pos/tables/:id/move', ...staffOnly, async (req, res) => {
  const b = object(req.body, ['to_table_id'], 'body');
  send(res, await service.move(tableId(req), id(b.to_table_id, 'to_table_id')));
});

router.post('/pos/tables/:id/merge', ...staffOnly, async (req, res) => {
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

router.post('/pos/tables/:id/quote', ...staffOnly, async (req, res) => {
  const b = object(req.body, ['discount_code', 'items', 'phone', 'redeem'], 'body');
  send(res, await service.quote(tableId(req), optionalText(b.discount_code, 'discount_code'), selection(b.items), reward(b)));
});

router.post('/pos/tables/:id/pay', ...staffOnly, async (req, res) => {
  const b = object(req.body, ['payment_method', 'expected_total', 'cash_received', 'discount_code', 'items', 'request_id',
    'customer_name', 'phone', 'redeem'], 'body');
  if (!['cash', 'vietqr', 'debt'].includes(b.payment_method)) fail('payment_method', 'Thanh toán là cash, vietqr hoặc debt.');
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

router.post('/pos/admin/tables', ...ownerOnly, async (req, res) => {
  const name = text(object(req.body, ['name'], 'body').name, 'name', 30);
  send(res, await uniqueName(() => repo.insert(name)), 201);
});

router.patch('/pos/admin/tables/:id', ...ownerOnly, async (req, res) => {
  const b = object(req.body, ['name', 'is_hidden'], 'body');
  if (b.is_hidden !== undefined && typeof b.is_hidden !== 'boolean') fail('is_hidden', 'is_hidden phải là true hoặc false.');
  const change = { name: b.name === undefined ? undefined : text(b.name, 'name', 30), is_hidden: b.is_hidden };
  send(res, await uniqueName(() => service.updateTable(tableId(req), change)));
});

module.exports = router;
