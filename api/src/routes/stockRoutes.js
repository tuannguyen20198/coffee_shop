// Kho, định mức, chi phí, lợi nhuận. Cần quyền kho.
const express = require('express');
const { can } = require('./identity');
const activityRepo = require('../repositories/activityRepository');
const { vnd } = require('../services/activityService');
const { AppError } = require('../errors');
const db = require('../repositories/db');
const repo = require('../repositories/stockRepository');
const { fail, object, text, optionalText, money, id, day, period } = require('./posInput');

const router = express.Router();
const manage = can('stock');
const log = (client, userId, message, detail) => activityRepo.add(client, userId, 'stock', message, detail);

function quantity(v, field, min = 0) {
  if (typeof v !== 'number' || !Number.isFinite(v) || v < min || v > 1_000_000) fail(field, 'Số lượng không hợp lệ.');
  return Math.round(v * 1000) / 1000;
}
const send = (res, data, status = 200) => res.status(status).json({ data });

router.get('/pos/admin/ingredients', ...manage, async (req, res) => send(res, await repo.listIngredients()));
router.post('/pos/admin/ingredients', ...manage, async (req, res) => {
  const b = object(req.body, ['name', 'unit', 'low_stock'], 'body');
  const input = { name: text(b.name, 'name', 80), unit: text(b.unit, 'unit', 20), low_stock: quantity(b.low_stock ?? 0, 'low_stock') };
  try {
    const row = await repo.insertIngredient(input);
    await log(db, req.user.id, `Thêm nguyên liệu ${row.name}`, { entity: 'ingredient', entityId: row.id, after: row });
    send(res, row, 201);
  } catch (err) {
    if (err.code === '23505') fail('name', 'Nguyên liệu này đã có.');
    throw err;
  }
});
router.post('/pos/admin/ingredients/:id/moves', ...manage, async (req, res) => {
  const b = object(req.body, ['kind', 'quantity', 'unit_price', 'note'], 'body');
  if (!['in', 'out', 'adjust'].includes(b.kind)) fail('kind', 'Loại là in, out hoặc adjust.');
  const input = {
    kind: b.kind,
    quantity: quantity(b.quantity, 'quantity', b.kind === 'adjust' ? 0 : 0.001),
    unit_price: b.unit_price === undefined || b.unit_price === null ? null : money(b.unit_price, 'unit_price'),
    note: optionalText(b.note, 'note'),
    userId: req.user.id,
  };
  const ingredientId = id(req.params.id, 'id');
  const row = await db.withTransaction(async (client) => {
    const before = await repo.lockIngredient(client, ingredientId);
    const after = await repo.move(client, ingredientId, input);
    if (after) {
      const what = { in: 'Nhập kho', out: 'Xuất bỏ', adjust: 'Kiểm kê' }[input.kind];
      const price = input.unit_price === null ? '' : `, giá ${vnd(input.unit_price)}`;
      await log(client, req.user.id, `${what} ${after.name}: ${input.quantity} ${after.unit}${price}`,
        { entity: 'ingredient', entityId: ingredientId, before: { stock: before.stock }, after: { stock: after.stock, note: input.note } });
    }
    return after;
  });
  if (!row) throw new AppError(404, 'NOT_FOUND', 'Không tìm thấy.');
  send(res, row, 201);
});
router.get('/pos/admin/ingredients/:id/moves', ...manage, async (req, res) =>
  send(res, await repo.history(id(req.params.id, 'id'))));

router.get('/pos/admin/recipes', ...manage, async (req, res) => send(res, await repo.listRecipes()));
router.put('/pos/admin/recipes', ...manage, async (req, res) => {
  const b = object(req.body, ['product_id', 'topping_id', 'items'], 'body');
  if ((b.product_id === undefined) === (b.topping_id === undefined)) fail('product_id', 'Chọn một món hoặc một topping.');
  if (!Array.isArray(b.items) || b.items.length > 50) fail('items', 'Định mức không đúng dạng.');
  const items = b.items.map((i) => {
    object(i, ['ingredient_id', 'quantity'], 'items');
    return { ingredient_id: id(i.ingredient_id, 'ingredient_id'), quantity: quantity(i.quantity, 'quantity', 0.001) };
  });
  const target = {
    productId: b.product_id === undefined ? null : id(b.product_id, 'product_id'),
    toppingId: b.topping_id === undefined ? null : id(b.topping_id, 'topping_id'),
    items,
  };
  try {
    await db.withTransaction(async (client) => {
      const before = await repo.recipeSummary(client, target);
      await repo.replaceRecipe(client, target);
      const after = await repo.recipeSummary(client, target);
      await log(client, req.user.id, `Sửa định mức ${after.name}`, {
        entity: target.productId ? 'product' : 'topping', entityId: target.productId ?? target.toppingId,
        before: { recipe: before.recipe }, after: { recipe: after.recipe },
      });
    });
  } catch (err) {
    if (err.code === '23503') fail('items', 'Món, topping hoặc nguyên liệu không có.');
    throw err;
  }
  send(res, await repo.listRecipes());
});

router.post('/pos/admin/expenses', ...manage, async (req, res) => {
  const b = object(req.body, ['category', 'amount', 'note', 'spent_on'], 'body');
  const categories = ['ingredient', 'electric', 'water', 'rent', 'salary', 'packaging', 'other'];
  if (!categories.includes(b.category)) fail('category', 'Loại chi phí không đúng.');
  if (money(b.amount, 'amount') === 0) fail('amount', 'Số tiền phải lớn hơn 0.');
  const expense = await repo.insertExpense({
    category: b.category, amount: b.amount, note: optionalText(b.note, 'note'), spent_on: day(b.spent_on), userId: req.user.id,
  });
  await log(db, req.user.id, `Ghi chi phí ${vnd(expense.amount)}`, { entity: 'expense', entityId: expense.id, after: expense });
  send(res, expense, 201);
});

router.get('/pos/reports/profit', ...manage, async (req, res) => {
  const r = await repo.profit(day(req.query.date), period(req.query.period));
  // Mua nguyên liệu / bao bì đã nằm trong giá vốn (theo định mức) nên không trừ lần nữa.
  const sum = (list) => list.reduce((s, e) => s + e.amount, 0);
  const bought = r.expenses.filter((e) => ['ingredient', 'packaging'].includes(e.category));
  const operating = sum(r.expenses) - sum(bought);
  const gross = r.revenue - r.cogs;
  const purchases = r.imports + sum(bought);
  send(res, {
    ...r, gross_profit: gross, operating_cost: operating, total_cost: r.cogs + operating + r.waste,
    net_profit: gross - operating - r.waste, purchases, cash_result: r.revenue - operating - purchases,
  });
});

module.exports = router;
