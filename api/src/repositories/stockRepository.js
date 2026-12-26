// Kho, định mức, chi phí và số liệu lợi nhuận của quán cơm.
const db = require('./db');

const VN = "AT TIME ZONE 'Asia/Ho_Chi_Minh'";
const INGREDIENT = `id, name, unit, stock::float8 AS stock, low_stock::float8 AS low_stock, unit_cost,
  round(avg_cost)::int AS avg_cost, stock <= low_stock AS is_low`;

// Cộng hàng vào kho. Có giá thì tính lại giá bình quân; kho đang trống (hoặc chưa từng có giá) thì lấy giá mới.
async function receive(client, id, quantity, price) {
  const r = await client.query(
    `UPDATE ingredients SET stock = stock + $2::numeric, unit_cost = coalesce($3::int, unit_cost),
            avg_cost = CASE WHEN $3::int IS NULL THEN avg_cost
                            WHEN stock <= 0 OR avg_cost = 0 THEN $3::int
                            ELSE (stock * avg_cost + $2::numeric * $3::int) / (stock + $2::numeric) END
      WHERE id = $1 RETURNING ${INGREDIENT}`,
    [id, quantity, price],
  );
  return r.rows[0];
}

const rows = async (sql, params) => (await db.query(sql, params)).rows;

const listIngredients = () => rows(`SELECT ${INGREDIENT} FROM ingredients ORDER BY name`);

async function insertIngredient(i) {
  const r = await rows(`INSERT INTO ingredients (name, unit, low_stock) VALUES ($1, $2, $3) RETURNING ${INGREDIENT}`,
    [i.name, i.unit, i.low_stock]);
  return r[0];
}

async function lockIngredient(client, id) {
  return (await client.query('SELECT stock::float8 AS stock FROM ingredients WHERE id = $1 FOR UPDATE', [id])).rows[0];
}

// Tên món / topping và định mức dạng chữ, cho nhật ký.
async function recipeSummary(client, { productId, toppingId }) {
  const { rows: [target] } = await client.query(
    'SELECT name FROM products WHERE id = $1 UNION ALL SELECT name FROM toppings WHERE id = $2', [productId, toppingId]);
  const { rows: parts } = await client.query(
    `SELECT i.name, r.quantity::float8 AS quantity, i.unit FROM recipe_items r JOIN ingredients i ON i.id = r.ingredient_id
      WHERE r.product_id = $1 OR r.topping_id = $2 ORDER BY i.name`, [productId, toppingId]);
  return { name: target?.name, recipe: parts.map((p) => `${p.name} ${p.quantity} ${p.unit}`) };
}

// in: nhập thêm (kèm giá mới); out: xuất bỏ; adjust: quantity là số đếm được thực tế.
async function move(client, id, m) {
  const current = (await client.query('SELECT stock::float8 AS stock FROM ingredients WHERE id = $1 FOR UPDATE', [id])).rows[0];
  if (!current) return undefined;
  const delta = m.kind === 'in' ? m.quantity : m.kind === 'out' ? -m.quantity : m.quantity - current.stock;
  await client.query(
    `INSERT INTO stock_moves (ingredient_id, kind, quantity, unit_price, note, created_by, cost)
     SELECT $1::bigint, $2, $3, $4, $5, $6, avg_cost FROM ingredients WHERE id = $1::bigint`,
    [id, m.kind, delta, m.unit_price, m.note, m.userId],
  );
  if (m.kind === 'in') return receive(client, id, delta, m.unit_price);
  const r = await client.query(`UPDATE ingredients SET stock = stock + $2 WHERE id = $1 RETURNING ${INGREDIENT}`, [id, delta]);
  return r.rows[0];
}

const history = (id) =>
  rows(
    `SELECT m.kind, m.quantity::float8 AS quantity, m.unit_price, m.note, o.order_code,
            to_char(m.created_at ${VN}, 'YYYY-MM-DD HH24:MI') AS at
       FROM stock_moves m LEFT JOIN pos_orders o ON o.id = m.order_id
      WHERE m.ingredient_id = $1 ORDER BY m.id DESC LIMIT 100`,
    [id],
  );

const listRecipes = () =>
  rows('SELECT product_id, topping_id, ingredient_id, quantity::float8 AS quantity FROM recipe_items ORDER BY id');

async function replaceRecipe(client, { productId, toppingId, items }) {
  await client.query('DELETE FROM recipe_items WHERE product_id = $1 OR topping_id = $2', [productId, toppingId]);
  for (const i of items) {
    await client.query('INSERT INTO recipe_items (product_id, topping_id, ingredient_id, quantity) VALUES ($1, $2, $3, $4)',
      [productId, toppingId, i.ingredient_id, i.quantity]);
  }
}

// Bán một đơn: trừ kho theo định mức, ghi giá vốn vào đơn.
async function consume(client, orderCode, userId, sold) {
  // Combo trừ cả định mức của món bên trong.
  const lines = [...sold, ...sold.flatMap((l) => (l.parts ?? []).map((p) => ({
    product_id: Number(p.product_id), quantity: p.quantity * l.quantity, toppings: [],
  })))];
  const recipes = (await client.query(
    `SELECT product_id, topping_id, ingredient_id, quantity::float8 AS quantity FROM recipe_items
      WHERE product_id = ANY($1::bigint[]) OR topping_id = ANY($2::bigint[])`,
    [lines.map((l) => l.product_id), lines.flatMap((l) => l.toppings.map((t) => t.id))],
  )).rows;
  const used = new Map();
  const add = (recipe, times) => used.set(recipe.ingredient_id, (used.get(recipe.ingredient_id) || 0) + recipe.quantity * times);
  for (const line of lines) {
    for (const r of recipes) {
      if (r.product_id !== null && Number(r.product_id) === line.product_id) add(r, line.quantity);
      const topping = r.topping_id !== null && line.toppings.find((t) => t.id === Number(r.topping_id));
      if (topping) add(r, topping.quantity * line.quantity);
    }
  }
  if (used.size === 0) return;
  const orderId = (await client.query('SELECT id FROM pos_orders WHERE order_code = $1', [orderCode])).rows[0].id;
  let cost = 0;
  // Theo thứ tự mã để hai đơn cùng lúc không khóa chéo nhau.
  for (const [ingredientId, quantity] of [...used].sort((a, b) => Number(a[0]) - Number(b[0]))) {
    const r = await client.query('UPDATE ingredients SET stock = stock - $2 WHERE id = $1 RETURNING avg_cost::float8 AS avg_cost', [ingredientId, quantity]);
    cost += r.rows[0].avg_cost * quantity;
    await client.query(
      "INSERT INTO stock_moves (ingredient_id, kind, quantity, order_id, created_by) VALUES ($1, 'sale', $2, $3, $4)",
      [ingredientId, -quantity, orderId, userId],
    );
  }
  await client.query('UPDATE pos_orders SET cogs = $2 WHERE id = $1', [orderId, Math.round(cost)]);
}

// Hủy đơn: trả nguyên liệu về kho.
async function restore(client, orderCode, userId) {
  const sold = (await client.query(
    `SELECT m.ingredient_id, m.quantity, m.order_id FROM stock_moves m JOIN pos_orders o ON o.id = m.order_id
      WHERE o.order_code = $1 AND m.kind = 'sale' ORDER BY m.ingredient_id`,
    [orderCode],
  )).rows;
  for (const m of sold) {
    await client.query('UPDATE ingredients SET stock = stock - $2::numeric WHERE id = $1', [m.ingredient_id, m.quantity]);
    await client.query(
      "INSERT INTO stock_moves (ingredient_id, kind, quantity, order_id, created_by) VALUES ($1, 'return', -($2::numeric), $3, $4)",
      [m.ingredient_id, m.quantity, m.order_id, userId],
    );
  }
}

async function insertExpense(e) {
  const r = await rows(
    `INSERT INTO expenses (category, amount, note, spent_on, created_by) VALUES ($1, $2, $3, $4, $5)
     RETURNING id, category, amount, note, to_char(spent_on, 'YYYY-MM-DD') AS spent_on`,
    [e.category, e.amount, e.note, e.spent_on, e.userId],
  );
  return r[0];
}

// $1 = ngày, $2 = kỳ (day/week/month/year).
const inPeriod = (expr) => `date_trunc($2, (${expr})::timestamp) = date_trunc($2, $1::date::timestamp)`;
const localDate = (col) => `(${col} ${VN})::date`;

async function profit(day, period) {
  const p = [day, period];
  const paid = `o.status = 'paid' AND ${inPeriod(localDate('o.created_at'))}`;
  const [sales] = await rows(
    `SELECT coalesce(sum(total), 0)::int AS revenue, coalesce(sum(cogs), 0)::int AS cogs FROM pos_orders o WHERE ${paid}`, p);
  const expenses = await rows(
    `SELECT id, category, amount, note, to_char(spent_on, 'YYYY-MM-DD') AS spent_on
       FROM expenses WHERE ${inPeriod('spent_on')} ORDER BY expenses.spent_on DESC, id DESC`, p);
  const [imports] = await rows(
    `SELECT coalesce(round(sum(quantity * unit_price)), 0)::int AS value FROM stock_moves
      WHERE kind = 'in' AND ${inPeriod(localDate('created_at'))}`, p);
  const consumption = await rows(
    `SELECT i.name, i.unit, (-sum(m.quantity))::float8 AS quantity
       FROM stock_moves m JOIN ingredients i ON i.id = m.ingredient_id
      WHERE m.kind IN ('sale','return') AND ${inPeriod(localDate('m.created_at'))}
      GROUP BY i.name, i.unit HAVING sum(m.quantity) <> 0 ORDER BY i.name`, p);
  const missing = await rows(
    `SELECT i.product_name AS name FROM pos_order_items i JOIN pos_orders o ON o.id = i.order_id
      WHERE ${paid} AND i.parts = '[]' AND NOT EXISTS (SELECT 1 FROM recipe_items r WHERE r.product_id = i.product_id)
     UNION
     SELECT part->>'name' FROM pos_order_items i JOIN pos_orders o ON o.id = i.order_id, jsonb_array_elements(i.parts) part
      WHERE ${paid} AND NOT EXISTS (SELECT 1 FROM recipe_items r WHERE r.product_id = (part->>'product_id')::bigint)
     ORDER BY 1`, p);
  // Xuất bỏ và kiểm kê thiếu (âm), trừ đi phần kiểm kê dư.
  const [waste] = await rows(
    `SELECT coalesce(round(-sum(quantity * cost)), 0)::int AS value FROM stock_moves
      WHERE kind IN ('out','adjust') AND cost IS NOT NULL AND ${inPeriod(localDate('created_at'))}`, p);
  return { ...sales, expenses, imports: imports.value, waste: waste.value, consumption, missing_recipe: missing.map((m) => m.name) };
}

module.exports = {
  receive, lockIngredient, recipeSummary, listIngredients, insertIngredient, move, history, listRecipes, replaceRecipe, consume, restore, insertExpense, profit,
};
