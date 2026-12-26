// Món khách tự gọi ở bàn, chờ nhân viên nhận (Row Level Security giới hạn trong quán).
const db = require('./db');

const rows = async (text, params, client = db) => (await client.query(text, params)).rows;
const one = async (text, params, client) => (await rows(text, params, client))[0];

const tableByToken = (token) => one('SELECT id, name FROM pos_tables WHERE qr_token = $1 AND NOT is_hidden', [token]);
const tablesWithToken = () => rows('SELECT id, name, qr_token FROM pos_tables WHERE NOT is_hidden ORDER BY id');
const resetToken = (id, client) => one(
  "UPDATE pos_tables SET qr_token = replace(gen_random_uuid()::text, '-', '') WHERE id = $1 RETURNING id, name, qr_token", [id], client);

const findByRequest = (requestId, client) => one(
  'SELECT id, total, status FROM pos_table_requests WHERE request_id = $1', [requestId], client);
const pendingCount = async (tableId, client) => (await one(
  "SELECT count(*) AS n FROM pos_table_requests WHERE table_id = $1 AND status = 'pending'", [tableId], client)).n;
const insert = (r, client) => one(
  `INSERT INTO pos_table_requests (table_id, request_id, items, summary, total) VALUES ($1, $2, $3, $4, $5)
   RETURNING id, total, status`,
  [r.tableId, r.requestId, JSON.stringify(r.items), JSON.stringify(r.summary), r.total], client);

const pending = () => rows(
  `SELECT r.id, r.table_id, t.name AS table_name, r.summary, r.total, r.created_at
     FROM pos_table_requests r JOIN pos_tables t ON t.id = r.table_id
    WHERE r.status = 'pending' ORDER BY r.id`);
const find = (id) => one('SELECT id, table_id, items, status FROM pos_table_requests WHERE id = $1', [id]);
const close = (id, status, userId) => one(
  "UPDATE pos_table_requests SET status = $2, handled_by = $3 WHERE id = $1 AND status = 'pending' RETURNING id",
  [id, status, userId]);

module.exports = { tableByToken, tablesWithToken, resetToken, findByRequest, pendingCount, insert, pending, find, close };
