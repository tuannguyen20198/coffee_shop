// Chấm công. Ngày, giờ theo giờ Việt Nam. Số phút chỉ tính lượt đã ra ca.
const db = require('./db');

const VN = "AT TIME ZONE 'Asia/Ho_Chi_Minh'";
const ENTRY = `a.id, to_char(a.clock_in ${VN}, 'DD/MM') AS day,
  to_char(a.clock_in ${VN}, 'HH24:MI') AS time_in, to_char(a.clock_out ${VN}, 'HH24:MI') AS time_out,
  coalesce(floor(extract(epoch FROM a.clock_out - a.clock_in) / 60), 0)::int AS minutes`;

async function open(userId) {
  const { rows } = await db.query(`SELECT ${ENTRY} FROM pos_attendance a WHERE a.user_id = $1 AND a.clock_out IS NULL`, [userId]);
  return rows[0];
}

// Lượt của mình trong hôm nay.
async function today(userId) {
  const { rows } = await db.query(
    `SELECT ${ENTRY} FROM pos_attendance a
      WHERE a.user_id = $1 AND (a.clock_in ${VN})::date = (now() ${VN})::date ORDER BY a.clock_in`,
    [userId],
  );
  return rows;
}

// Đang trong ca rồi thì không mở thêm (bấm hai lần không tạo hai lượt).
async function clockIn(userId) {
  await db.query(
    'INSERT INTO pos_attendance (user_id) VALUES ($1) ON CONFLICT (shop_id, user_id) WHERE clock_out IS NULL DO NOTHING',
    [userId],
  );
}

async function clockOut(userId) {
  await db.query('UPDATE pos_attendance SET clock_out = now() WHERE user_id = $1 AND clock_out IS NULL', [userId]);
}

// Mọi lượt trong kỳ chứa ngày `day` (day | week | month | year).
async function inPeriod(day, period) {
  const { rows } = await db.query(
    `SELECT ${ENTRY}, u.email FROM pos_attendance a JOIN users u ON u.id = a.user_id
      WHERE date_trunc($2, (a.clock_in ${VN})::date::timestamp) = date_trunc($2, $1::date::timestamp)
      ORDER BY u.email, a.clock_in`,
    [day, period],
  );
  return rows;
}

// Chủ quán sửa giờ (quên ra ca…): giờ mới cùng ngày với lượt đó. Giờ ra phải sau giờ vào.
async function fix(client, id, timeIn, timeOut) {
  const { rows } = await client.query(
    `UPDATE pos_attendance SET
       clock_in = ((clock_in ${VN})::date + $2::time) ${VN},
       clock_out = ((clock_in ${VN})::date + $3::time) ${VN}
      WHERE id = $1
      RETURNING user_id, to_char(clock_in ${VN}, 'DD/MM') AS day`,
    [id, timeIn, timeOut],
  );
  if (!rows[0]) return undefined;
  const who = await client.query('SELECT email FROM users WHERE id = $1', [rows[0].user_id]);
  return { day: rows[0].day, email: who.rows[0].email };
}

// Giờ vào / ra hiện tại (giờ Việt Nam), để ghi nhật ký trước khi sửa.
async function times(client, id) {
  return (await client.query(
    `SELECT to_char(clock_in AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI') AS time_in,
            to_char(clock_out AT TIME ZONE 'Asia/Ho_Chi_Minh', 'HH24:MI') AS time_out
       FROM pos_attendance WHERE id = $1 FOR UPDATE`, [id])).rows[0];
}

module.exports = { times, open, today, clockIn, clockOut, inPeriod, fix };
