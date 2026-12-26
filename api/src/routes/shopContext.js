// Đặt ngữ cảnh quán cho request: header X-Shop là đường dẫn (slug) của quán. Đặt trước mọi route.
const db = require('../repositories/db');
const { contextFor } = require('../services/shopService');

async function shopContext(req, res, next) {
  req.shop = await contextFor(req.get('x-shop'));
  db.runInShop(req.shop, next);
}

module.exports = shopContext;
