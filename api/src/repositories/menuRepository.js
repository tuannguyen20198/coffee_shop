// Đọc thực đơn từ database. Chỉ đọc ghi, không tính toán.
const db = require('./db');

// Món đang bán (không ẩn) kèm nhóm, theo thứ tự hiển thị.
async function listVisibleProducts() {
  const { rows } = await db.query(
    `SELECT p.id, p.category_id, c.name AS category_name, p.name, p.description, p.image_url, p.base_price
       FROM products p
       JOIN categories c ON c.id = p.category_id
      WHERE NOT p.is_hidden
      ORDER BY c.sort_order, c.id, p.sort_order, p.id`,
  );
  return rows;
}

// Tùy chọn đang bật của các món cho trước.
async function listVisibleOptions(productIds, client = db) {
  if (productIds.length === 0) return [];
  const { rows } = await client.query(
    `SELECT id, product_id, option_group, name, price_delta, is_default
       FROM product_options
      WHERE product_id = ANY($1::bigint[]) AND NOT is_hidden
      ORDER BY product_id, option_group, sort_order, id`,
    [productIds],
  );
  return rows;
}

// Các món được gọi trong giỏ (kể cả món đang ẩn, để báo đúng món nào hết).
async function findProductsByIds(productIds, client = db) {
  const { rows } = await client.query(
    'SELECT id, name, base_price, is_hidden FROM products WHERE id = ANY($1::bigint[])',
    [productIds],
  );
  return rows;
}

module.exports = { listVisibleProducts, listVisibleOptions, findProductsByIds };
