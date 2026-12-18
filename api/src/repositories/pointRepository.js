// Đọc ghi sổ điểm point_history. Số điểm hiện có = balance_after của dòng mới nhất.
const db = require('./db');

async function getBalance(userId, client = db) {
  const { rows } = await client.query(
    `SELECT balance_after FROM point_history
      WHERE user_id = $1
      ORDER BY created_at DESC, id DESC
      LIMIT 1`,
    [userId],
  );
  return rows[0] ? rows[0].balance_after : 0;
}

// Thêm một dòng (chỉ thêm, không sửa, không xóa dòng cũ).
async function insert(client, { userId, orderId, pointsChange, balanceAfter, reason }) {
  await client.query(
    `INSERT INTO point_history (user_id, order_id, points_change, balance_after, reason)
     VALUES ($1, $2, $3, $4, $5)`,
    [userId, orderId, pointsChange, balanceAfter, reason],
  );
}

module.exports = { getBalance, insert };
