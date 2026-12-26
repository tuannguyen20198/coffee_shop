// Ăn tại quán: mở bàn, gọi thêm, bưng món, bỏ món, chuyển bàn, thu tiền. Tiền do server tính.
const { AppError } = require('../errors');
const db = require('../repositories/db');
const repo = require('../repositories/posRepository');
const tables = require('../repositories/tableRepository');
const stock = require('../repositories/stockRepository');
const posService = require('./posService');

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
    if (item.served && user.role !== 'owner') {
      throw new AppError(403, 'FORBIDDEN', 'Món đã bưng ra, chỉ chủ quán bỏ được.');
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

// Tổng phải thu của bàn sau mã giảm giá.
async function bill(client, orderCode, discountCode) {
  const { items } = await repo.findByCode(orderCode, client);
  const lines = items.map((i) => ({ ...i, product_id: Number(i.product_id) }));
  const subtotal = lines.reduce((sum, l) => sum + l.line_total, 0);
  let discount = 0;
  let code = null;
  if (discountCode) {
    const found = await repo.findDiscount(client, discountCode);
    discount = posService.discountAmount(found, lines, subtotal);
    code = found.code;
  }
  return { lines, subtotal, discount, discountCode: code, total: subtotal - discount };
}

async function quote(tableId, discountCode) {
  const { subtotal, discount, total } = await bill(db, (await need(db, tableId)).order_code, discountCode);
  return { subtotal, discount, total };
}

async function pay(userId, tableId, { method, expectedTotal, cashReceived, discountCode }) {
  const code = await locked(async (client) => {
    const order = await need(client, tableId);
    const b = await bill(client, order.order_code, discountCode);
    if (b.total !== expectedTotal) {
      throw new AppError(409, 'TOTAL_CHANGED', 'Bàn vừa đổi món. Xem lại số tiền rồi thu.', { total: b.total });
    }
    if (method === 'cash' && cashReceived < b.total) {
      throw new AppError(400, 'CASH_NOT_ENOUGH', 'Tiền khách đưa chưa đủ.', { total: b.total });
    }
    await tables.pay(client, order.id, { ...b, method, cashReceived: method === 'cash' ? cashReceived : null });
    await stock.consume(client, order.order_code, userId, b.lines);
    return order.order_code;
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

module.exports = { list, addItems, setServed, removeItem, move, quote, pay, updateTable };
