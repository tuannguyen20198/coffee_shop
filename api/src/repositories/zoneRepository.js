// Khu vực giao hàng và phí từng khu.
const db = require('./db');

const COLUMNS = 'id, name, fee, is_hidden';

const list = async () => (await db.query(`SELECT ${COLUMNS} FROM pos_delivery_zones ORDER BY fee, id`)).rows;
const active = async (client = db) =>
  (await client.query(`SELECT ${COLUMNS} FROM pos_delivery_zones WHERE NOT is_hidden ORDER BY fee, id`)).rows;

async function insert(client, { name, fee }) {
  return (await client.query(`INSERT INTO pos_delivery_zones (name, fee) VALUES ($1, $2) RETURNING ${COLUMNS}`, [name, fee])).rows[0];
}

async function update(client, id, { name, fee, is_hidden }) {
  const { rows } = await client.query(
    `UPDATE pos_delivery_zones SET name = coalesce($2, name), fee = coalesce($3, fee), is_hidden = coalesce($4, is_hidden)
      WHERE id = $1 RETURNING ${COLUMNS}`,
    [id, name ?? null, fee ?? null, is_hidden ?? null],
  );
  return rows[0];
}

async function lock(client, id) {
  return (await client.query('SELECT id, name, fee, is_hidden FROM pos_delivery_zones WHERE id = $1 FOR UPDATE', [id])).rows[0];
}

module.exports = { lock, list, active, insert, update };
