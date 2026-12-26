const db = require('./db');

async function list(userId, client = db) {
  const { rows } = await client.query('SELECT permission FROM pos_permissions WHERE user_id = $1 ORDER BY permission', [userId]);
  return rows.map((r) => r.permission);
}

async function replace(client, userId, permissions) {
  await client.query('DELETE FROM pos_permissions WHERE user_id = $1', [userId]);
  await client.query('INSERT INTO pos_permissions (user_id, permission) SELECT $1, unnest($2::text[])', [userId, permissions]);
}

module.exports = { list, replace };
