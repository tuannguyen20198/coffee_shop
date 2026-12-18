// Đọc bảng vouchers. Không có cột "đã dùng bao nhiêu lượt": đếm từ các đơn đã dùng.
const db = require('./db');

const COLUMNS = `id, code, discount_type, discount_value, max_discount, min_order_amount,
                 starts_at, ends_at, max_uses, max_uses_per_customer, is_active`;

// forUpdate: khóa dòng voucher tới hết giao dịch để hai đơn không cùng lấy lượt cuối.
async function findByCode(code, { client = db, forUpdate = false } = {}) {
  const sql = forUpdate
    ? `SELECT ${COLUMNS} FROM vouchers WHERE upper(code) = upper($1) FOR UPDATE`
    : `SELECT ${COLUMNS} FROM vouchers WHERE upper(code) = upper($1)`;
  const { rows } = await client.query(sql, [code]);
  return rows[0] || null;
}

// Số đơn chưa hủy đã dùng voucher: tổng và của riêng khách này.
async function countUsage(voucherId, userId, client = db) {
  const { rows } = await client.query(
    `SELECT count(*) AS total, count(*) FILTER (WHERE user_id = $2) AS by_customer
       FROM orders
      WHERE voucher_id = $1 AND status <> 'cancelled'`,
    [voucherId, userId],
  );
  return { total: rows[0].total, byCustomer: rows[0].by_customer };
}

module.exports = { findByCode, countUsage };
