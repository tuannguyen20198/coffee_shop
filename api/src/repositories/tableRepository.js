// Bàn và đơn đang mở của bàn.
const db = require('./db');

const TABLE_COLUMNS = 'id, name, is_hidden';

async function list() {
  return (await db.query(`SELECT ${TABLE_COLUMNS} FROM pos_tables ORDER BY id`)).rows;
}

async function find(client, id) {
  return (await client.query(`SELECT ${TABLE_COLUMNS} FROM pos_tables WHERE id = $1`, [id])).rows[0];
}

async function insert(name) {
  return (await db.query(`INSERT INTO pos_tables (name) VALUES ($1) RETURNING ${TABLE_COLUMNS}`, [name])).rows[0];
}

async function update(client, id, { name, is_hidden }) {
  const { rows } = await client.query(
    `UPDATE pos_tables SET name = coalesce($2, name), is_hidden = coalesce($3, is_hidden) WHERE id = $1 RETURNING ${TABLE_COLUMNS}`,
    [id, name ?? null, is_hidden ?? null],
  );
  return rows[0];
}

async function openOrder(client, tableId) {
  const { rows } = await client.query(
    "SELECT id, order_code FROM pos_orders WHERE table_id = $1 AND status = 'pending'",
    [tableId],
  );
  return rows[0];
}

async function createOrder(client, { orderCode, requestId, userId, tableId }) {
  const { rows } = await client.query(
    `INSERT INTO pos_orders (order_code, request_id, created_by, status, payment_method, total, source, table_id)
     VALUES ($1, $2, $3, 'pending', 'cash', 0, 'table', $4) RETURNING id, order_code`,
    [orderCode, requestId, userId, tableId],
  );
  return rows[0];
}

async function batchExists(client, batchId) {
  return (await client.query('SELECT 1 FROM pos_order_items WHERE batch_id = $1 LIMIT 1', [batchId])).rowCount > 0;
}

async function addItems(client, orderId, batchId, lines) {
  for (const l of lines) {
    await client.query(
      `INSERT INTO pos_order_items (order_id, product_id, product_name, toppings, note, unit_price, quantity, line_total, batch_id)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)`,
      [orderId, l.product_id, l.product_name, JSON.stringify(l.toppings), l.note, l.unit_price, l.quantity, l.line_total, batchId],
    );
  }
}

// Tổng của đơn đang mở = tổng các dòng.
async function recount(client, orderId) {
  await client.query(
    'UPDATE pos_orders SET total = (SELECT coalesce(sum(line_total), 0) FROM pos_order_items WHERE order_id = $1) WHERE id = $1',
    [orderId],
  );
}

async function setServed(client, orderId, itemId, served) {
  const { rowCount } = await client.query('UPDATE pos_order_items SET served = $3 WHERE id = $2 AND order_id = $1', [orderId, itemId, served]);
  return rowCount > 0;
}

async function findItem(client, orderId, itemId) {
  return (await client.query('SELECT served FROM pos_order_items WHERE id = $2 AND order_id = $1', [orderId, itemId])).rows[0];
}

async function removeItem(client, orderId, itemId, userId) {
  await client.query(
    `INSERT INTO pos_removed_items (order_id, product_name, quantity, line_total, served, removed_by)
     SELECT order_id, product_name, quantity, line_total, served, $3 FROM pos_order_items WHERE id = $2 AND order_id = $1`,
    [orderId, itemId, userId],
  );
  await client.query('DELETE FROM pos_order_items WHERE id = $2 AND order_id = $1', [orderId, itemId]);
  const { rows } = await client.query('SELECT count(*)::int AS n FROM pos_order_items WHERE order_id = $1', [orderId]);
  return rows[0].n;
}

async function move(client, orderId, tableId) {
  await client.query('UPDATE pos_orders SET table_id = $2 WHERE id = $1', [orderId, tableId]);
}

async function pay(client, orderId, { method, total, discount, discountCode, cashReceived, debtor }) {
  await client.query(
    `UPDATE pos_orders SET status = 'paid', payment_method = $2, total = $3, discount = $4, discount_code = $5, cash_received = $6,
            customer_name = $7, customer_phone = $8
      WHERE id = $1`,
    [orderId, method, total, discount, discountCode, cashReceived, debtor?.name ?? null, debtor?.phone ?? null],
  );
}

// Phần khách trả riêng thành một đơn đã thu của cùng bàn.
async function createPaidSplit(client, o) {
  const { rows } = await client.query(
    `INSERT INTO pos_orders (order_code, request_id, created_by, status, payment_method, total, discount, discount_code,
                             cash_received, source, table_id, customer_name, customer_phone)
     VALUES ($1, $2, $3, 'paid', $4, $5, $6, $7, $8, 'table', $9, $10, $11) RETURNING id`,
    [o.orderCode, o.requestId, o.userId, o.method, o.total, o.discount, o.discountCode, o.cashReceived, o.tableId,
      o.debtor?.name ?? null, o.debtor?.phone ?? null],
  );
  return rows[0].id;
}

// Chuyển `quantity` suất của một dòng sang đơn khác. Giữ nguyên giờ gọi để số suất trong ngày không đổi.
async function moveItem(client, fromId, toId, itemId, quantity) {
  const { rowCount } = await client.query(
    'UPDATE pos_order_items SET order_id = $2 WHERE id = $3 AND order_id = $1 AND quantity = $4',
    [fromId, toId, itemId, quantity],
  );
  if (rowCount > 0) return;
  await client.query(
    `INSERT INTO pos_order_items (order_id, product_id, product_name, toppings, note, unit_price, quantity, line_total,
                                  batch_id, served, added_at)
     SELECT $2, product_id, product_name, toppings, note, unit_price, $4::int, unit_price * $4::int, batch_id, served, added_at
       FROM pos_order_items WHERE id = $3 AND order_id = $1`,
    [fromId, toId, itemId, quantity],
  );
  await client.query(
    `UPDATE pos_order_items SET quantity = quantity - $3::int, line_total = unit_price * (quantity - $3::int)
      WHERE id = $2 AND order_id = $1`,
    [fromId, itemId, quantity],
  );
}

async function moveAllItems(client, fromId, toId) {
  await client.query('UPDATE pos_order_items SET order_id = $2 WHERE order_id = $1', [fromId, toId]);
}

module.exports = {
  createPaidSplit, moveItem, moveAllItems,
  list, find, insert, update, openOrder, createOrder, batchExists, addItems, recount, setServed, findItem, removeItem, move, pay,
};
