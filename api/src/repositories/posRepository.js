// Đọc ghi database cho bán tại quầy. SQL luôn dùng $1, không ghép chuỗi giá trị.
const db = require('./db');
const { applyCombos } = require('../services/comboService');

const VN = "AT TIME ZONE 'Asia/Ho_Chi_Minh'";
// Hết món chỉ tính trong ngày báo (giờ Việt Nam).
const SOLD_OUT = `coalesce(sold_out_on = (now() ${VN})::date, false)`;
// Suất còn lại hôm nay (NULL: không giới hạn). Đơn chưa hủy đều giữ suất, kể cả đơn online chờ lấy.
const REMAINING = `CASE WHEN daily_limit IS NOT NULL THEN greatest(daily_limit - (
    SELECT coalesce(sum(i.quantity * ((i.product_id = products.id)::int
             + coalesce((SELECT sum((p->>'quantity')::int) FROM jsonb_array_elements(i.parts) p
                          WHERE (p->>'product_id')::bigint = products.id), 0))), 0)
      FROM pos_order_items i JOIN pos_orders o ON o.id = i.order_id
     WHERE o.status <> 'cancelled' AND (i.added_at ${VN})::date = (now() ${VN})::date), 0)::int END`;

// Thành phần của các combo, kèm tên món.
const COMBO_ITEMS = `SELECT c.combo_id, c.product_id, c.quantity, p.name
  FROM pos_combo_items c JOIN products p ON p.id = c.product_id`;

async function menu() {
  const categories = await db.query('SELECT id, name FROM categories ORDER BY sort_order, id');
  const products = await db.query(
    `SELECT id, category_id, name, base_price AS price, image_url, is_hidden, ${SOLD_OUT} AS sold_out,
            daily_limit, ${REMAINING} AS remaining, earns_point
       FROM products ORDER BY sort_order, id`,
  );
  const toppings = await db.query('SELECT id, name, price, is_hidden FROM toppings ORDER BY sort_order, id');
  // Mã đang bật và còn trong ngày áp dụng, để nhân viên chạm chọn (server vẫn kiểm lại khi bán).
  const discounts = await db.query(
    `SELECT code FROM pos_discounts
      WHERE is_active AND (now() ${VN})::date BETWEEN starts_on AND ends_on ORDER BY code`,
  );
  const combos = await db.query(`${COMBO_ITEMS} ORDER BY c.combo_id, p.sort_order, p.id`);
  return {
    categories: categories.rows, products: applyCombos(products.rows, combos.rows), toppings: toppings.rows, discounts: discounts.rows,
  };
}

// Các món được gọi, kèm món bên trong nếu là combo.
async function findProducts(client, ids) {
  const combos = await client.query(`${COMBO_ITEMS} WHERE c.combo_id = ANY($1::bigint[])`, [ids]);
  const { rows } = await client.query(
    `SELECT id, name, base_price AS price, is_hidden, ${SOLD_OUT} AS sold_out, ${REMAINING} AS remaining, earns_point
       FROM products WHERE id = ANY($1::bigint[])`,
    [[...ids, ...combos.rows.map((c) => c.product_id)]],
  );
  return applyCombos(rows, combos.rows);
}

async function findToppings(client, ids) {
  const { rows } = await client.query('SELECT id, name, price, is_hidden FROM toppings WHERE id = ANY($1::bigint[])', [ids]);
  return rows;
}

// Xếp hàng các lần tạo đơn để không trùng mã và không trùng request_id.
async function lockOrderCodes(client) {
  await client.query("SELECT pg_advisory_xact_lock(hashtext('pos_orders.order_code'))");
}

// TTB-<yymmdd>-<số thứ tự trong ngày, giờ Việt Nam>
async function nextOrderCode(client) {
  const { rows } = await client.query(
    `SELECT to_char(now() ${VN}, 'YYMMDD') AS day,
            (SELECT count(*) + 1 FROM pos_orders WHERE (created_at ${VN})::date = (now() ${VN})::date)::int AS n`,
  );
  return `TTB-${rows[0].day}-${String(rows[0].n).padStart(3, '0')}`;
}

async function insertOrder(client, o, lines) {
  const { rows } = await client.query(
    `INSERT INTO pos_orders (order_code, request_id, created_by, status, payment_method, total, cash_received, note,
                             discount_code, discount, customer_name, customer_phone, points_used)
     VALUES ($1, $2, $3, 'paid', $4, $5, $6, $7, $8, $9, $10, $11, $12) RETURNING id`,
    [o.orderCode, o.requestId, o.userId, o.paymentMethod, o.total, o.cashReceived, o.note, o.discountCode, o.discount,
      o.debtor?.name ?? null, o.debtor?.phone ?? o.phone ?? null, o.pointsUsed ?? 0],
  );
  await insertLines(client, rows[0].id, lines);
}

// Dùng chung cho đơn tại quầy, đơn bàn và đơn online.
async function insertLines(client, orderId, lines, batchId = null) {
  for (const l of lines) {
    await client.query(
      `INSERT INTO pos_order_items (order_id, product_id, product_name, toppings, note, unit_price, quantity, line_total,
                                    parts, points, batch_id)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)`,
      [orderId, l.product_id, l.product_name, JSON.stringify(l.toppings), l.note, l.unit_price, l.quantity, l.line_total,
        JSON.stringify(l.parts ?? []), l.points ?? 0, batchId],
    );
  }
}

const ORDER_SELECT = `SELECT o.order_code, o.request_id, o.status, o.payment_method, o.total, o.cash_received, o.note, o.discount_code, o.discount, o.points_used,
    o.created_at, o.cancel_reason, o.source, o.customer_name, o.customer_phone, o.pickup_at, o.progress, o.delivery_address, o.delivery_fee, o.delivery_zone,
    (SELECT t.name FROM pos_tables t WHERE t.id = o.table_id) AS table_name,
    (SELECT json_agg(json_build_object('id', i.id, 'served', i.served, 'product_id', i.product_id, 'product_name', i.product_name,
              'toppings', i.toppings, 'note', i.note, 'unit_price', i.unit_price,
              'quantity', i.quantity, 'line_total', i.line_total, 'parts', i.parts, 'points', i.points) ORDER BY i.id)
       FROM pos_order_items i WHERE i.order_id = o.id) AS items
  FROM pos_orders o`;

async function findByRequestId(requestId, client = db) {
  const { rows } = await client.query(`${ORDER_SELECT} WHERE o.request_id = $1`, [requestId]);
  return rows[0];
}

async function findByCode(code, client = db) {
  const { rows } = await client.query(`${ORDER_SELECT} WHERE o.order_code = $1`, [code]);
  return rows[0];
}

async function listByDay(day) {
  const { rows } = await db.query(`${ORDER_SELECT} WHERE (o.created_at ${VN})::date = $1::date ORDER BY o.id DESC`, [day]);
  return rows;
}

// Tìm ở mọi ngày theo một phần mã đơn, số điện thoại hoặc tên khách; mới nhất trước.
async function search(text) {
  // Ký tự % và _ người dùng gõ là chữ thường, không phải ký hiệu tìm.
  const pattern = `%${text.replace(/[\\%_]/g, '\\$&')}%`;
  const { rows } = await db.query(
    `${ORDER_SELECT} WHERE o.order_code ILIKE $1 OR o.customer_phone ILIKE $1 OR o.customer_name ILIKE $1
      ORDER BY o.id DESC LIMIT 50`,
    [pattern],
  );
  return rows;
}

// Đơn online chưa thu tiền, giờ lấy sớm trước.
async function listOpenOnline() {
  const { rows } = await db.query(`${ORDER_SELECT} WHERE o.source = 'online' AND o.status = 'pending' ORDER BY o.pickup_at, o.id`);
  return rows;
}

async function cancel(code, userId, reason, client = db) {
  const { rowCount } = await client.query(
    `UPDATE pos_orders SET status = 'cancelled', cancelled_at = now(), cancelled_by = $2, cancel_reason = $3
      WHERE order_code = $1 AND status <> 'cancelled'`,
    [code, userId, reason],
  );
  return rowCount > 0;
}

// Báo cáo một kỳ chứa ngày `day`. Chỉ tính đơn đã thanh toán (đơn hủy không tính doanh thu).
// period: day | week (từ thứ Hai) | month | year. $1 = ngày, $2 = kỳ.
async function report(day, period = 'day') {
  const inPeriod = (col) => `date_trunc($2, (${col} ${VN})::date::timestamp) = date_trunc($2, $1::date::timestamp)`;
  const q = async (sql, params = [day, period]) => (await db.query(sql, params)).rows;
  const [summary] = await q(
    `SELECT coalesce(sum(total), 0)::int AS revenue, count(*)::int AS orders,
            coalesce(sum(discount), 0)::int AS discount_total,
            coalesce(sum(delivery_fee), 0)::int AS delivery_total,
            coalesce(sum(total) FILTER (WHERE source = 'online'), 0)::int AS online_revenue,
            coalesce(sum(total) FILTER (WHERE payment_method = 'cash'), 0)::int AS cash_revenue,
            coalesce(sum(total) FILTER (WHERE payment_method = 'vietqr'), 0)::int AS transfer_revenue,
            coalesce(sum(total) FILTER (WHERE payment_method = 'debt'), 0)::int AS debt_revenue,
            coalesce(sum(total) FILTER (WHERE (created_at ${VN})::time >= '10:00'
                                          AND (created_at ${VN})::time < '12:30'), 0)::int AS peak_revenue
       FROM pos_orders WHERE status = 'paid' AND ${inPeriod('created_at')}`,
  );
  const by_hour = await q(
    `SELECT extract(hour FROM created_at ${VN})::int AS hour, sum(total)::int AS revenue
       FROM pos_orders WHERE status = 'paid' AND ${inPeriod('created_at')} GROUP BY 1 ORDER BY 1`,
  );
  const last_7_days = await q(
    `SELECT to_char(d, 'YYYY-MM-DD') AS day, coalesce(sum(o.total), 0)::int AS revenue
       FROM generate_series($1::date - 6, $1::date, '1 day') AS d
       LEFT JOIN pos_orders o ON o.status = 'paid' AND (o.created_at ${VN})::date = d::date
      GROUP BY d ORDER BY d`,
    [day],
  );
  const dishes = await q(
    `SELECT i.product_name AS name, sum(i.quantity)::int AS quantity, sum(i.line_total)::int AS revenue
       FROM pos_order_items i JOIN pos_orders o ON o.id = i.order_id
      WHERE o.status = 'paid' AND ${inPeriod('o.created_at')}
      GROUP BY 1 ORDER BY quantity DESC, revenue DESC, name`,
  );
  const toppings = await q(
    `SELECT t->>'name' AS name, sum((t->>'quantity')::int * i.quantity)::int AS quantity
       FROM pos_order_items i JOIN pos_orders o ON o.id = i.order_id,
            jsonb_array_elements(i.toppings) t
      WHERE o.status = 'paid' AND ${inPeriod('o.created_at')}
      GROUP BY 1 ORDER BY quantity DESC, name`,
  );
  return { summary, by_hour, last_7_days, dishes, toppings };
}

// Chủ quán quản lý thực đơn.
async function insertCategory(name, client = db) {
  const { rows } = await client.query(
    `INSERT INTO categories (name, sort_order)
     VALUES ($1, (SELECT coalesce(max(sort_order), 0) + 1 FROM categories)) RETURNING id, name`,
    [name],
  );
  return rows[0];
}

async function renameCategory(id, name, client = db) {
  const { rows } = await client.query('UPDATE categories SET name = $2 WHERE id = $1 RETURNING id, name', [id, name]);
  return rows[0];
}

async function lockCategory(client, id) {
  return (await client.query('SELECT id, name FROM categories WHERE id = $1 FOR UPDATE', [id])).rows[0];
}

async function deleteCategory(id, client = db) {
  const { rows } = await client.query('DELETE FROM categories WHERE id = $1 RETURNING id, name', [id]);
  return rows[0];
}

async function insertProduct(p, client = db) {
  const { rows } = await client.query(
    `INSERT INTO products (category_id, name, base_price, image_url, sort_order, daily_limit, earns_point)
     VALUES ($1, $2, $3, $4, (SELECT coalesce(max(sort_order), 0) + 1 FROM products), $5, $6)
     RETURNING id, category_id, name, base_price AS price, image_url, is_hidden, daily_limit, earns_point`,
    [p.category_id, p.name, p.price, p.image_url ?? null, p.daily_limit ?? null, p.earns_point ?? false],
  );
  return rows[0];
}

// Ô không gửi (null) thì giữ nguyên.
async function updateProduct(id, p, client = db) {
  const { rows } = await client.query(
    `UPDATE products SET category_id = coalesce($2, category_id), name = coalesce($3, name),
            base_price = coalesce($4, base_price), image_url = coalesce($5, image_url),
            is_hidden = coalesce($6, is_hidden), daily_limit = CASE WHEN $7 THEN $8::int ELSE daily_limit END,
            earns_point = coalesce($9, earns_point), updated_at = now()
      WHERE id = $1
     RETURNING id, category_id, name, base_price AS price, image_url, is_hidden, daily_limit, earns_point`,
    // daily_limit: null là bỏ giới hạn, không gửi là giữ nguyên.
    [id, p.category_id ?? null, p.name ?? null, p.price ?? null, p.image_url ?? null, p.is_hidden ?? null,
      p.daily_limit !== undefined, p.daily_limit ?? null, p.earns_point ?? null],
  );
  return rows[0];
}

async function insertTopping(t, client = db) {
  const { rows } = await client.query(
    'INSERT INTO toppings (name, price) VALUES ($1, $2) RETURNING id, name, price, is_hidden',
    [t.name, t.price],
  );
  return rows[0];
}

async function updateTopping(id, t, client = db) {
  const { rows } = await client.query(
    `UPDATE toppings SET name = coalesce($2, name), price = coalesce($3, price), is_hidden = coalesce($4, is_hidden)
      WHERE id = $1 RETURNING id, name, price, is_hidden`,
    [id, t.name ?? null, t.price ?? null, t.is_hidden ?? null],
  );
  return rows[0];
}

// Bản ghi trước khi sửa, khóa tới hết giao dịch để ghi nhật ký đúng "từ → sang".
async function lockProduct(client, id) {
  const { rows } = await client.query('SELECT name, base_price AS price, is_hidden, daily_limit, earns_point, coalesce(sold_out_on = (now() AT TIME ZONE \'Asia/Ho_Chi_Minh\')::date, false) AS sold_out FROM products WHERE id = $1 FOR UPDATE', [id]);
  return rows[0];
}

async function lockTopping(client, id) {
  const { rows } = await client.query('SELECT name, price, is_hidden FROM toppings WHERE id = $1 FOR UPDATE', [id]);
  return rows[0];
}

async function setSoldOut(client, id, soldOut) {
  const { rows } = await client.query(
    `UPDATE products SET sold_out_on = CASE WHEN $2 THEN (now() ${VN})::date END WHERE id = $1 RETURNING id, name`,
    [id, soldOut],
  );
  return rows[0];
}

// Thứ tự hiện ở màn bán và trang khách = vị trí của mã trong danh sách.
async function reorderProducts(ids) {
  await db.query(
    `UPDATE products p SET sort_order = o.n FROM unnest($1::bigint[]) WITH ORDINALITY AS o(id, n) WHERE p.id = o.id`,
    [ids],
  );
}

async function reorderCategories(ids) {
  await db.query(
    `UPDATE categories c SET sort_order = o.n FROM unnest($1::bigint[]) WITH ORDINALITY AS o(id, n) WHERE c.id = o.id`,
    [ids],
  );
}

// Thay toàn bộ thành phần của combo (mảng rỗng: thành món thường).
// Combo không lồng nhau: trả false nếu món bên trong là combo, hoặc món này đang nằm trong combo khác.
async function setComboItems(client, comboId, items) {
  if (items.length > 0) {
    const { rowCount } = await client.query(
      'SELECT 1 FROM pos_combo_items WHERE combo_id = ANY($1::bigint[]) OR product_id = $2 LIMIT 1',
      [items.map((i) => i.product_id), comboId],
    );
    if (rowCount > 0) return false;
  }
  await client.query('DELETE FROM pos_combo_items WHERE combo_id = $1', [comboId]);
  for (const i of items) {
    await client.query('INSERT INTO pos_combo_items (combo_id, product_id, quantity) VALUES ($1, $2, $3)',
      [comboId, i.product_id, i.quantity]);
  }
  return true;
}

// Thành phần combo dạng chữ, cho nhật ký.
async function comboSummary(client, comboId) {
  const { rows } = await client.query(`${COMBO_ITEMS} WHERE c.combo_id = $1 ORDER BY p.name`, [comboId]);
  return rows.map((r) => `${r.name} × ${r.quantity}`);
}

// Mã giảm giá tại quầy.
const DISCOUNT_COLUMNS = `id, code, discount_type, discount_value, product_id, min_total,
  to_char(starts_on, 'YYYY-MM-DD') AS starts_on, to_char(ends_on, 'YYYY-MM-DD') AS ends_on,
  to_char(from_time, 'HH24:MI') AS from_time, to_char(to_time, 'HH24:MI') AS to_time, max_uses, is_active`;

// Kèm ngày, giờ hiện tại ở Việt Nam và số lượt đã dùng (đơn hủy không tính).
async function findDiscount(client, code) {
  const { rows } = await client.query(
    `SELECT ${DISCOUNT_COLUMNS},
            to_char(now() ${VN}, 'YYYY-MM-DD') AS today, to_char(now() ${VN}, 'HH24:MI') AS now_time,
            (SELECT count(*)::int FROM pos_orders o WHERE o.status <> 'cancelled' AND upper(o.discount_code) = upper(d.code)) AS used
       FROM pos_discounts d WHERE upper(code) = upper($1)`,
    [code],
  );
  return rows[0];
}

async function listDiscounts() {
  return (await db.query(`SELECT ${DISCOUNT_COLUMNS} FROM pos_discounts ORDER BY id DESC`)).rows;
}

async function insertDiscount(d, client = db) {
  const { rows } = await client.query(
    `INSERT INTO pos_discounts (code, discount_type, discount_value, product_id, min_total, starts_on, ends_on,
                                from_time, to_time, max_uses)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10) RETURNING ${DISCOUNT_COLUMNS}`,
    [d.code, d.discount_type, d.discount_value, d.product_id, d.min_total, d.starts_on, d.ends_on,
      d.from_time, d.to_time, d.max_uses],
  );
  return rows[0];
}

async function lockDiscount(client, id) {
  return (await client.query(`SELECT ${DISCOUNT_COLUMNS} FROM pos_discounts WHERE id = $1 FOR UPDATE`, [id])).rows[0];
}

async function setDiscountActive(id, active, client = db) {
  const { rows } = await client.query(
    `UPDATE pos_discounts SET is_active = $2 WHERE id = $1 RETURNING ${DISCOUNT_COLUMNS}`,
    [id, active],
  );
  return rows[0];
}

// Nhân viên quán (bảng shop_members; Row Level Security giới hạn trong quán đang chọn).
async function listStaff() {
  return (await db.query(
    `SELECT u.id, u.email, m.role FROM shop_members m JOIN users u ON u.id = m.user_id
      WHERE u.deleted_at IS NULL ORDER BY m.role, u.email`)).rows;
}

// Vai trò ở quán này của một email: chưa có tài khoản thì undefined.
async function roleOf(client, email) {
  return (await client.query(
    `SELECT coalesce((SELECT role FROM shop_members m WHERE m.user_id = u.id), 'customer') AS role
       FROM users u WHERE lower(u.email) = lower($1) FOR UPDATE`, [email])).rows[0]?.role;
}

async function lockStaff(client, id) {
  return (await client.query(
    `SELECT u.id, u.email, m.role FROM shop_members m JOIN users u ON u.id = m.user_id
      WHERE m.user_id = $1 AND m.role = 'staff' FOR UPDATE`, [id])).rows[0];
}

// Email chưa có thì tạo tài khoản, rồi nhận vào quán; chủ quán thì không đổi (trả undefined).
async function addStaff(email, client) {
  const user = (await client.query(
    `INSERT INTO users (email, role) VALUES ($1, 'customer')
     ON CONFLICT (lower(email)) DO UPDATE SET email = users.email
     RETURNING id, email`, [email])).rows[0];
  const member = (await client.query(
    `INSERT INTO shop_members (user_id, role) VALUES ($1, 'staff')
     ON CONFLICT (shop_id, user_id) DO UPDATE SET role = 'staff' WHERE shop_members.role <> 'owner'
     RETURNING role`, [user.id])).rows[0];
  return member && { ...user, role: member.role };
}

async function removeStaff(id, client) {
  const { rows } = await client.query(
    `DELETE FROM shop_members m USING users u
      WHERE u.id = m.user_id AND m.user_id = $1 AND m.role = 'staff' RETURNING u.id, u.email, 'customer' AS role`, [id]);
  return rows[0];
}

module.exports = {
  roleOf, lockStaff, lockCategory, comboSummary, lockDiscount,
  setSoldOut, reorderProducts, reorderCategories, lockProduct, lockTopping, findDiscount, listDiscounts, insertDiscount, setDiscountActive, listStaff, addStaff, removeStaff,
  setComboItems, insertLines, menu, findProducts, findToppings, lockOrderCodes, nextOrderCode, insertOrder, findByRequestId, findByCode,
  search, listByDay, listOpenOnline, cancel, report, insertCategory, renameCategory, deleteCategory, insertProduct, updateProduct, insertTopping, updateTopping,
};
