// Ăn tại quán: mở bàn, gọi thêm, bưng món, bỏ món, chuyển bàn, thu tiền. Tiền do server tính.
const { AppError } = require('../errors');
const db = require('../repositories/db');
const repo = require('../repositories/posRepository');
const tables = require('../repositories/tableRepository');
const stock = require('../repositories/stockRepository');
const posService = require('./posService');
const loyalty = require('./loyaltyService');

const notFound = (message) => new AppError(404, 'NOT_FOUND', message);
const busy = () => new AppError(409, 'TABLE_BUSY', 'Bàn đó đang có khách.');

// Mọi thao tác ghi xếp hàng chung với việc tạo đơn: hai điện thoại cùng bấm cũng không giẫm nhau.
const locked = (work) => db.withTransaction(async (client) => {
  await repo.lockOrderCodes(client);
  return work(client);
});

async function need(client, tableId) {
  const open = await tables.openOrder(client, tableId);
  if (!open) throw new AppError(409, 'TABLE_EMPTY', 'Bàn này không còn đơn mở. Tải lại nhé.');
  return open;
}

async function view(table) {
  const open = await tables.openOrder(db, table.id);
  return { ...table, order: open ? posService.format(await repo.findByCode(open.order_code)) : null };
}

const list = async () => Promise.all((await tables.list()).map(view));

async function get(tableId) {
  const table = await tables.find(db, tableId);
  if (!table) throw notFound('Không có bàn này.');
  return view(table);
}

async function addItems(userId, tableId, { requestId, items }) {
  await locked(async (client) => {
    const table = await tables.find(client, tableId);
    if (!table || table.is_hidden) throw notFound('Không có bàn này.');
    const batchId = `table:${requestId}`;
    if (await tables.batchExists(client, batchId)) return; // bấm lại khi mạng chậm
    const { lines } = await posService.price(client, { items });
    const order = (await tables.openOrder(client, tableId))
      ?? (await tables.createOrder(client, { orderCode: await repo.nextOrderCode(client), requestId: batchId, userId, tableId }));
    await tables.addItems(client, order.id, batchId, lines);
    await tables.recount(client, order.id);
  });
  return get(tableId);
}

async function setServed(tableId, itemId, served) {
  await locked(async (client) => {
    const order = await need(client, tableId);
    if (!(await tables.setServed(client, order.id, itemId, served))) throw notFound('Không có món này.');
  });
  return get(tableId);
}

// Món đã bưng ra chỉ chủ quán bỏ được. Bỏ hết món thì đơn tự hủy, bàn trống.
async function removeItem(user, tableId, itemId) {
  await locked(async (client) => {
    const order = await need(client, tableId);
    const item = await tables.findItem(client, order.id, itemId);
    if (!item) throw notFound('Không có món này.');
    if (item.served && !user.canRemoveServed) {
      throw new AppError(403, 'FORBIDDEN', 'Món đã bưng ra, bạn không có quyền bỏ.');
    }
    const left = await tables.removeItem(client, order.id, itemId, user.id);
    await tables.recount(client, order.id);
    if (left === 0) await repo.cancel(order.order_code, user.id, 'Bỏ hết món', client);
  });
  return get(tableId);
}

async function move(tableId, toId) {
  await locked(async (client) => {
    const order = await need(client, tableId);
    const target = await tables.find(client, toId);
    if (!target || target.is_hidden) throw notFound('Không có bàn này.');
    if (await tables.openOrder(client, toId)) throw busy();
    await tables.move(client, order.id, toId);
  });
  return get(toId);
}

// Gộp bàn: chuyển hết món sang bàn đang có khách, đơn cũ đóng lại với 0 đồng.
async function merge(userId, tableId, toId) {
  if (tableId === toId) throw new AppError(400, 'VALIDATION_FAILED', 'Chọn một bàn khác để gộp.');
  await locked(async (client) => {
    const order = await need(client, tableId);
    const target = await tables.find(client, toId);
    if (!target) throw notFound('Không có bàn này.');
    const into = await need(client, toId);
    await tables.moveAllItems(client, order.id, into.id);
    await tables.recount(client, into.id);
    await tables.recount(client, order.id);
    await repo.cancel(order.order_code, userId, `Gộp vào ${target.name}`, client);
  });
  return get(toId);
}

// Các dòng được chọn để trả riêng (selection = [{ id, quantity }]); không chọn gì là trả cả bàn.
function pick(items, selection) {
  if (!selection) return items;
  return selection.map(({ id, quantity }) => {
    const item = items.find((i) => Number(i.id) === id);
    if (!item || quantity > item.quantity) {
      throw new AppError(409, 'TABLE_CHANGED', 'Món của bàn vừa đổi. Đóng lại rồi chọn món lần nữa.');
    }
    return { ...item, quantity, line_total: item.unit_price * quantity };
  });
}

// Tổng phải thu sau mã giảm giá, của cả bàn hoặc phần được chọn.
async function bill(client, orderCode, discountCode, selection, { phone, redeem } = {}) {
  const { items } = await repo.findByCode(orderCode, client);
  const lines = pick(items, selection).map((i) => ({ ...i, product_id: Number(i.product_id) }));
  const subtotal = lines.reduce((sum, l) => sum + l.line_total, 0);
  let discount = 0;
  let code = null;
  if (discountCode) {
    const found = await repo.findDiscount(client, discountCode);
    discount = posService.discountAmount(found, lines, subtotal);
    code = found.code;
  }
  let pointsUsed = 0;
  if (redeem) {
    discount += await loyalty.reward(client, { phone, lines, remaining: subtotal - discount });
    pointsUsed = loyalty.NEEDED;
  }
  // Chọn đủ mọi món thì coi như trả cả bàn.
  const whole = lines.length === items.length
    && lines.every((l) => l.quantity === items.find((i) => i.id === l.id).quantity);
  return { lines, whole, subtotal, discount, discountCode: code, pointsUsed, total: subtotal - discount };
}

async function quote(tableId, discountCode, selection, customer) {
  const order = await need(db, tableId);
  const { subtotal, discount, total } = await bill(db, order.order_code, discountCode, selection, customer);
  return { subtotal, discount, total };
}

async function pay(userId, tableId, { method, expectedTotal, cashReceived, discountCode, selection, requestId, debtor, phone, redeem }) {
  const code = await locked(async (client) => {
    // Trả riêng mà bấm lại khi mạng chậm: trả đúng đơn đã thu, không thu hai lần.
    const splitId = selection ? `split:${requestId}` : null;
    const done = splitId && (await repo.findByRequestId(splitId, client));
    if (done) return done.order_code;

    const order = await need(client, tableId);
    const b = await bill(client, order.order_code, discountCode, selection, { phone: debtor?.phone ?? phone, redeem });
    if (b.total !== expectedTotal) {
      throw new AppError(409, 'TOTAL_CHANGED', 'Bàn vừa đổi món. Xem lại số tiền rồi thu.', { total: b.total });
    }
    if (method === 'cash' && cashReceived < b.total) {
      throw new AppError(400, 'CASH_NOT_ENOUGH', 'Tiền khách đưa chưa đủ.', { total: b.total });
    }
    const money = { ...b, method, debtor, phone, cashReceived: method === 'cash' ? cashReceived : null };
    let paidCode = order.order_code;
    if (b.whole) {
      await tables.pay(client, order.id, money);
    } else {
      paidCode = await repo.nextOrderCode(client);
      const newId = await tables.createPaidSplit(client, { ...money, orderCode: paidCode, requestId: splitId, userId, tableId });
      for (const l of b.lines) await tables.moveItem(client, order.id, newId, l.id, l.quantity);
      await tables.recount(client, order.id);
    }
    await stock.consume(client, paidCode, userId, b.lines);
    if (debtor) await posService.logDebt(client, userId, debtor, paidCode, b.total);
    if (b.pointsUsed) await posService.logReward(client, userId, debtor?.phone ?? phone, paidCode);
    return paidCode;
  });
  return posService.format(await repo.findByCode(code));
}

async function updateTable(tableId, change) {
  return locked(async (client) => {
    if (change.is_hidden && (await tables.openOrder(client, tableId))) throw busy();
    const table = await tables.update(client, tableId, change);
    if (!table) throw notFound('Không có bàn này.');
    return table;
  });
}

module.exports = { list, addItems, setServed, removeItem, move, merge, quote, pay, updateTable };
