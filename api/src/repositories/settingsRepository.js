// Cài đặt của quán cơm: một dòng duy nhất, chưa lưu thì dùng giá trị mặc định.
const db = require('./db');

const DEFAULTS = {
  open_time: '05:00', close_time: '14:00', online_mode: 'auto', qr_image_url: null,
  delivery_enabled: false, delivery_fee: 0, free_delivery_from: null,
  loyalty_enabled: false,
};
const COLUMNS = `to_char(open_time, 'HH24:MI') AS open_time, to_char(close_time, 'HH24:MI') AS close_time,
  online_mode, qr_image_url, delivery_enabled, delivery_fee, free_delivery_from, loyalty_enabled`;

async function get(client = db) {
  const { rows } = await client.query(`SELECT ${COLUMNS} FROM pos_settings`);
  return rows[0] ?? { ...DEFAULTS };
}

async function save(s, client = db) {
  const { rows } = await client.query(
    `INSERT INTO pos_settings (id, open_time, close_time, online_mode, qr_image_url,
                               delivery_enabled, delivery_fee, free_delivery_from, loyalty_enabled)
     VALUES (1, $1, $2, $3, $4, $5, $6, $7, $8)
     ON CONFLICT (id) DO UPDATE SET open_time = $1, close_time = $2, online_mode = $3, qr_image_url = $4,
       delivery_enabled = $5, delivery_fee = $6, free_delivery_from = $7, loyalty_enabled = $8, updated_at = now()
     RETURNING ${COLUMNS}`,
    [s.open_time, s.close_time, s.online_mode, s.qr_image_url, s.delivery_enabled, s.delivery_fee, s.free_delivery_from, s.loyalty_enabled],
  );
  return rows[0];
}

module.exports = { get, save };
