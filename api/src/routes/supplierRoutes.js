// Nhà cung cấp, nhập hàng, công nợ. Cần quyền kho. Tiền do server tính.
const express = require('express');
const { can } = require('./identity');
const { AppError } = require('../errors');
const db = require('../repositories/db');
const repo = require('../repositories/supplierRepository');
const activityRepo = require('../repositories/activityRepository');
const { vnd } = require('../services/activityService');
const { fail, isInt, object, text, optionalText, money, id, day } = require('./posInput');

const router = express.Router();
const manage = can('stock');
const send = (res, data, status = 200) => res.status(status).json({ data });
const notFound = (message) => new AppError(404, 'NOT_FOUND', message);
const log = (client, userId, message, detail) => activityRepo.add(client, userId, 'stock', message, detail);
const METHODS = { drawer: 'tiền trong ngăn kéo', cash: 'tiền mặt ngoài', vietqr: 'chuyển khoản' };
const method = (v) => {
  if (!Object.hasOwn(METHODS, v)) fail('method', 'Cách trả là drawer, cash hoặc vietqr.');
  return v;
};
// Xếp hàng các lần nhập và trả, để bấm lại không ghi đôi và không trả quá số nợ.
const locked = (work) => db.withTransaction(async (client) => {
  await client.query("SELECT pg_advisory_xact_lock(hashtext('pos_purchases'))");
  return work(client);
});

router.get('/pos/admin/suppliers', ...manage, async (req, res) => send(res, await repo.list()));

router.get('/pos/admin/suppliers/:id', ...manage, async (req, res) => {
  const supplierId = id(req.params.id, 'id');
  const supplier = await repo.find(db, supplierId);
  if (!supplier) throw notFound('Không có nhà cung cấp này.');
  send(res, { ...supplier, payments: await repo.payments(supplierId) });
});

async function saveSupplier(res, status, userId, work, supplierId) {
  try {
    const row = await db.withTransaction(async (client) => {
      const before = supplierId ? await repo.find(client, supplierId) : null;
      const after = await work(client);
      if (after) {
        await log(client, userId, `${before ? 'Sửa' : 'Thêm'} nhà cung cấp ${after.name}`,
          { entity: 'supplier', entityId: after.id, before, after });
      }
      return after;
    });
    if (!row) throw notFound('Không có nhà cung cấp này.');
    send(res, row, status);
  } catch (err) {
    if (err.code === '23505') fail('name', 'Nhà cung cấp này đã có.');
    throw err;
  }
}

router.post('/pos/admin/suppliers', ...manage, async (req, res) => {
  const b = object(req.body, ['name', 'phone', 'note'], 'body');
  const input = { name: text(b.name, 'name', 80), phone: optionalText(b.phone, 'phone'), note: optionalText(b.note, 'note') };
  await saveSupplier(res, 201, req.user.id, (c) => repo.insert(c, input));
});

router.patch('/pos/admin/suppliers/:id', ...manage, async (req, res) => {
  const b = object(req.body, ['name', 'phone', 'note', 'is_hidden'], 'body');
  if (b.is_hidden !== undefined && typeof b.is_hidden !== 'boolean') fail('is_hidden', 'is_hidden phải là true hoặc false.');
  const change = {
    name: b.name === undefined ? undefined : text(b.name, 'name', 80),
    phone: b.phone === undefined ? undefined : optionalText(b.phone, 'phone'),
    note: b.note === undefined ? undefined : optionalText(b.note, 'note'),
    is_hidden: b.is_hidden,
  };
  const supplierId = id(req.params.id, 'id');
  await saveSupplier(res, 200, req.user.id, (c) => repo.update(c, supplierId, change), supplierId);
});

router.post('/pos/admin/suppliers/:id/pay', ...manage, async (req, res) => {
  const b = object(req.body, ['request_id', 'amount', 'method'], 'body');
  const supplierId = id(req.params.id, 'id');
  const requestId = text(b.request_id, 'request_id', 100);
  const amount = money(b.amount, 'amount');
  if (amount === 0) fail('amount', 'Số tiền trả phải lớn hơn 0.');
  const how = method(b.method);
  await locked(async (client) => {
    if (await repo.findPayment(client, requestId)) return; // bấm lại khi mạng chậm
    const supplier = await repo.find(client, supplierId);
    if (!supplier) throw notFound('Không có nhà cung cấp này.');
    if (amount > supplier.balance) {
      throw new AppError(409, 'DEBT_CHANGED', `Quán chỉ còn nợ ${vnd(supplier.balance)}.`, { balance: supplier.balance });
    }
    await repo.insertPayment(client, { requestId, supplierId, amount, method: how, userId: req.user.id });
    await log(client, req.user.id, `Trả nợ ${supplier.name}: ${vnd(amount)} (${METHODS[how]})`, {
      entity: 'supplier', entityId: supplierId, before: { balance: supplier.balance }, after: { balance: supplier.balance - amount },
    });
  });
  send(res, { ...(await repo.find(db, supplierId)), payments: await repo.payments(supplierId) });
});

router.get('/pos/admin/purchases', ...manage, async (req, res) => send(res, await repo.purchases()));

function parseItems(list) {
  if (!Array.isArray(list) || !isInt(list.length, 1, 50)) fail('items', 'Phiếu nhập cần từ 1 đến 50 dòng.');
  return list.map((raw) => {
    object(raw, ['ingredient_id', 'quantity', 'unit_price'], 'items');
    const q = raw.quantity;
    if (typeof q !== 'number' || !Number.isFinite(q) || q < 0.001 || q > 1_000_000) fail('quantity', 'Số lượng không hợp lệ.');
    const quantity = Math.round(q * 1000) / 1000;
    const unit_price = money(raw.unit_price, 'unit_price');
    return { ingredient_id: id(raw.ingredient_id, 'ingredient_id'), quantity, unit_price, line_total: Math.round(quantity * unit_price) };
  });
}

router.post('/pos/admin/purchases', ...manage, async (req, res) => {
  const b = object(req.body, ['request_id', 'supplier_id', 'purchased_on', 'items', 'paid', 'method', 'note'], 'body');
  const items = parseItems(b.items);
  const total = items.reduce((sum, i) => sum + i.line_total, 0);
  if (total > 100_000_000) fail('items', 'Phiếu lớn quá, tách làm nhiều phiếu.');
  const supplierId = b.supplier_id === undefined || b.supplier_id === null ? null : id(b.supplier_id, 'supplier_id');
  // Không gửi số đã trả là trả đủ.
  const paid = b.paid === undefined || b.paid === null ? total : money(b.paid, 'paid');
  if (paid > total) fail('paid', `Trả nhiều hơn tổng phiếu (${vnd(total)}).`);
  if (paid < total && !supplierId) fail('supplier_id', 'Còn nợ thì phải chọn nhà cung cấp.');
  const how = paid > 0 ? method(b.method) : null;
  const input = {
    requestId: text(b.request_id, 'request_id', 100), supplierId, purchasedOn: day(b.purchased_on), items, total,
    note: optionalText(b.note, 'note'), userId: req.user.id,
  };
  let created = true;
  const purchaseId = await locked(async (client) => {
    const existing = await repo.purchaseByRequest(client, input.requestId);
    if (existing) {
      created = false;
      return existing.id;
    }
    let newId;
    try {
      newId = await repo.insertPurchase(client, input);
    } catch (err) {
      if (err.code === '23503') fail('items', 'Nhà cung cấp hoặc nguyên liệu không có.');
      throw err;
    }
    if (paid > 0) {
      await repo.insertPayment(client, {
        requestId: `purchase:${newId}`, supplierId, purchaseId: newId, amount: paid, method: how, userId: req.user.id,
      });
    }
    const saved = await repo.findPurchase(client, newId);
    await log(client, req.user.id,
      `Nhập hàng ${vnd(total)}${saved.supplier_name ? ` từ ${saved.supplier_name}` : ''}, đã trả ${vnd(paid)}`,
      { entity: 'purchase', entityId: newId });
    return newId;
  });
  send(res, await repo.findPurchase(db, purchaseId), created ? 201 : 200);
});

router.post('/pos/admin/purchases/:id/cancel', ...manage, async (req, res) => {
  const reason = text(object(req.body, ['reason'], 'body').reason, 'reason');
  const purchaseId = id(req.params.id, 'id');
  await locked(async (client) => {
    const purchase = await repo.findPurchase(client, purchaseId);
    if (!purchase) throw notFound('Không có phiếu này.');
    if (await repo.cancelPurchase(client, purchaseId, req.user.id, reason)) {
      await log(client, req.user.id, `Hủy phiếu nhập ${vnd(purchase.total)}. Lý do: ${reason}`,
        { entity: 'purchase', entityId: purchaseId });
    }
  });
  send(res, await repo.findPurchase(db, purchaseId));
});

module.exports = router;
