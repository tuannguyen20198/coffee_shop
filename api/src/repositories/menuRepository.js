// Đọc thực đơn từ database. Chỉ đọc ghi, không tính toán.
const db = require('./db');

// Món đang bán (không ẩn) kèm nhóm, theo thứ tự hiển thị. categoryId = null: mọi nhóm.
async function listVisibleProducts({ categoryId = null } = {}) {
  const { rows } = await db.query(
    `SELECT p.id, p.category_id, c.name AS category_name, p.name, p.description, p.image_url, p.base_price
       FROM products p
       JOIN categories c ON c.id = p.category_id
      WHERE NOT p.is_hidden
        AND ($1::bigint IS NULL OR p.category_id = $1::bigint)
      ORDER BY c.sort_order, c.id, p.sort_order, p.id`,
    [categoryId],
  );
  return rows;
}

// Nhóm món có tồn tại không (lọc theo nhóm không có → 404 CATEGORY_NOT_FOUND).
async function categoryExists(categoryId) {
  const { rows } = await db.query('SELECT 1 FROM categories WHERE id = $1', [categoryId]);
  return rows.length > 0;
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

// Một món kèm nhóm, KỂ CẢ món đang ẩn (việc 23 trả is_available: false). Không có → undefined.
async function findProductWithCategory(productId) {
  const { rows } = await db.query(
    `SELECT p.id, p.category_id, c.name AS category_name, p.name, p.description, p.image_url, p.base_price, p.is_hidden
       FROM products p
       JOIN categories c ON c.id = p.category_id
      WHERE p.id = $1`,
    [productId],
  );
  return rows[0];
}

module.exports = { listVisibleProducts, categoryExists, listVisibleOptions, findProductsByIds, findProductWithCategory };
