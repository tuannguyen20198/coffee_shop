// Màn hình bếp: một danh sách món cần làm, cũ trước.
const express = require('express');
const { can } = require('./identity');
const { AppError } = require('../errors');
const db = require('../repositories/db');
const repo = require('../repositories/kitchenRepository');
const { toVnIso } = require('../services/time');
const { fail, object, id } = require('./posInput');

const router = express.Router();
const list = async () => (await repo.tickets()).map((t) => ({ ...t, due_at: toVnIso(t.due_at) }));

router.get('/pos/kitchen', ...can('kitchen'), async (req, res) => res.json({ data: await list() }));

router.post('/pos/kitchen/:code/done', ...can('kitchen'), async (req, res) => {
  const { item_ids: ids } = object(req.body, ['item_ids'], 'body');
  if (!Array.isArray(ids) || ids.length > 200) fail('item_ids', 'Danh sách món không đúng.');
  const itemIds = ids.map((v) => id(v, 'item_ids'));
  if (!(await repo.done(db, req.params.code, itemIds))) throw new AppError(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn.');
  res.json({ data: await list() });
});

module.exports = router;
