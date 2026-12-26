// Khách gọi món ở bàn bằng mã QR. Món chỉ vào đơn bàn (và xuống bếp) khi nhân viên bấm Nhận.
const jwt = require('jsonwebtoken');
const config = require('../config');
const db = require('../repositories/db');
const repo = require('../repositories/tableRequestRepository');
const posRepo = require('../repositories/posRepository');
const posService = require('./posService');
const tableService = require('./tableService');
const { AppError } = require('../errors');

const MAX_PENDING = 5; // mỗi bàn, để một người bấm liên tục không ngập màn hình quầy
const QR_PAGE = 'table-qr';

const unknownTable = () => new AppError(404, 'TABLE_NOT_FOUND', 'Mã bàn này không còn dùng được. Nhờ nhân viên giúp nhé.');

async function table(token) {
  const found = await repo.tableByToken(token);
  if (!found) throw unknownTable();
  return found;
}

async function submit(token, { requestId, items }) {
  const { id: tableId } = await table(token);
  return db.withTransaction(async (client) => {
    await posRepo.lockOrderCodes(client); // hai lần bấm cùng lúc xếp hàng
    const existing = await repo.findByRequest(requestId, client);
    if (existing) return { request: existing, created: false };
    if ((await repo.pendingCount(tableId, client)) >= MAX_PENDING) {
      throw new AppError(429, 'TOO_MANY_PENDING', 'Bàn mình đang có nhiều món chờ xác nhận, đợi nhân viên chút nhé.');
    }
    // Tính như ở quầy: món hết hay không có thì báo ngay cho khách.
    const { total } = await posService.price(client, { items });
    const { products, toppings } = await posRepo.menu();
    const nameOf = (list, id) => list.find((x) => Number(x.id) === id)?.name;
    const summary = items.map((i) => ({
      name: nameOf(products, i.product_id),
      quantity: i.quantity,
      toppings: i.toppings.map((t) => `${t.quantity} ${nameOf(toppings, t.id)}`),
      note: i.note,
    }));
    return { request: await repo.insert({ tableId, requestId, items, summary, total }, client), created: true };
  });
}

async function accept(userId, id) {
  const request = await repo.find(id);
  if (!request) throw new AppError(404, 'NOT_FOUND', 'Không có yêu cầu này.');
  if (request.status === 'rejected') throw new AppError(409, 'REQUEST_REJECTED', 'Yêu cầu này đã bị từ chối.');
  // Mã gọi món cố định theo yêu cầu: hai người cùng bấm Nhận cũng chỉ thêm một lần.
  await tableService.addItems(userId, request.table_id, { requestId: `qr:${id}`, items: request.items });
  await repo.close(id, 'accepted', userId);
}

async function reject(userId, id) {
  if (!(await repo.close(id, 'rejected', userId))) throw new AppError(409, 'REQUEST_HANDLED', 'Yêu cầu này đã được xử lý.');
}

// Vé ngắn để mở trang in mã QR bằng trình duyệt (trang đó không gửi được vé đăng nhập).
const signPrintKey = (shopId) => jwt.sign({ shop: shopId }, config.authSecret, { algorithm: 'HS256', audience: QR_PAGE, expiresIn: '15m' });
function readPrintKey(key) {
  try {
    return jwt.verify(String(key), config.authSecret, { algorithms: ['HS256'], audience: QR_PAGE }).shop;
  } catch {
    return null;
  }
}

module.exports = { table, submit, accept, reject, signPrintKey, readPrintKey };
