// Đặt ngữ cảnh quán cho request: header X-Shop là đường dẫn (slug) của quán. Đặt trước mọi route.
const db = require('../repositories/db');
const { contextFor, assertOpen } = require('../services/shopService');

async function shopContext(req, res, next) {
  req.shop = await contextFor(req.get('x-shop'));
  // Trang khách của quán bị khóa thì không xem thực đơn, không đặt được.
  await db.runInShop(req.shop, async () => {
    if (req.path.startsWith('/shop/') && req.path !== '/shop/info') await assertOpen();
    next();
  });
}

module.exports = shopContext;
