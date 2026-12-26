// Trang web ngoài API: giới thiệu phần mềm, và trang đặt món riêng của từng quán (/shop/<slug>).
const fs = require('node:fs');
const path = require('node:path');
const express = require('express');
const QRCode = require('qrcode');
const config = require('../config');
const repo = require('../repositories/shopRepository');
const db = require('../repositories/db');
const tableRequests = require('../repositories/tableRequestRepository');
const { readPrintKey } = require('../services/tableOrderService');

const HOME = path.join(__dirname, '..', 'pages', 'home.html');
const SHOP_APP = path.join(__dirname, '..', '..', 'public', 'index.html'); // bản dựng của app/lib/main_shop.dart
const DEFAULT_COLOR = '#6D3B1F';

const escape = (v) => String(v).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

// Gắn tên, màu, manifest của quán vào trang của app đặt món. Tên quán do người dùng đặt nên phải thoát ký tự.
function renderShopPage(html, shop) {
  const name = escape(shop.name);
  return html
    .replace(/<title>[^<]*<\/title>/, () => `<title>${name}</title>`)
    .replace(/(<meta name="description" content=")[^"]*/, (m, start) => `${start}Đặt món tại ${name}`)
    .replace(/(<meta name="apple-mobile-web-app-title" content=")[^"]*/, (m, start) => start + name)
    .replace(/(<meta name="theme-color" content=")[^"]*/, (m, start) => start + escape(shop.color || DEFAULT_COLOR))
    .replace(/(<link rel="manifest" href=")[^"]*/, (m, start) => `${start}shop/${shop.slug}/manifest.json`);
}

// Cài lên màn hình chính thì mỗi quán là một app riêng.
const manifest = (shop) => ({
  id: `/shop/${shop.slug}`,
  name: shop.name,
  short_name: shop.name,
  start_url: `/shop/${shop.slug}`,
  scope: `/shop/${shop.slug}`,
  display: 'standalone',
  background_color: '#FFFCF5',
  theme_color: shop.color || DEFAULT_COLOR,
  icons: [192, 512].map((n) => ({ src: `/icons/Icon-${n}.png`, sizes: `${n}x${n}`, type: 'image/png' })),
});

// Địa chỉ ghi trong mã QR: PUBLIC_URL nếu có đặt, không thì đúng địa chỉ đang mở trang này.
const shopLink = (req, shop) => `${config.publicUrl || `${req.protocol}://${req.get('host')}`}/shop/${shop.slug}`;

// Trang in ra giấy để dán ở quầy.
const qrPage = (shop, link) => `<!doctype html>
<html lang="vi"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Mã QR · ${escape(shop.name)}</title>
<style>
  body { font: 18px/1.4 system-ui, sans-serif; text-align: center; margin: 24px; color: #000; }
  h1 { font-size: 32px; margin: 0 0 4px; }
  img { width: min(100%, 420px); }
  p { overflow-wrap: anywhere; }
  button { font-size: 18px; padding: 12px 28px; }
  @media print { button { display: none; } }
</style></head>
<body>
  <h1>${escape(shop.name)}</h1>
  <p>Quét để gọi món</p>
  <img src="/shop/${shop.slug}/qr.png" alt="Mã QR trang gọi món">
  <p>${escape(link)}</p>
  <button onclick="print()">In</button>
</body></html>`;

const router = express.Router();

const missing = (res) => res.status(404).type('html').send('<!doctype html><meta charset="utf-8"><title>Không có quán này</title><p>Không có quán này.</p>');

router.get('/', (req, res) => res.sendFile(HOME));

// Trang in mã QR của mọi bàn; mở bằng đường dẫn có hạn 15 phút lấy trong app.
router.get('/print/tables', async (req, res) => {
  const shopId = readPrintKey(req.query.k);
  if (!shopId) return res.status(403).type('text').send('Đường dẫn in đã hết hạn. Lấy đường dẫn mới trong app.');
  const shop = await repo.profile(shopId, { query: db.system });
  const tables = await db.runInShop({ shopId, chosen: true }, () => tableRequests.tablesWithToken());
  const base = config.publicUrl || `${req.protocol}://${req.get('host')}`;
  const cards = await Promise.all(tables.map(async (t) => `<figure><h2>${escape(t.name)}</h2>
    <img src="${await QRCode.toDataURL(`${base}/shop/${shop.slug}?ban=${t.qr_token}`, { width: 480, margin: 2 })}" alt="">
    <figcaption>Quét để gọi món · ${escape(shop.name)}</figcaption></figure>`));
  res.set('Cache-Control', 'no-store').type('html').send(`<!doctype html>
<html lang="vi"><head><meta charset="utf-8"><title>Mã QR các bàn · ${escape(shop.name)}</title>
<style>
  body { font: 16px system-ui, sans-serif; margin: 12px; text-align: center; color: #000; }
  figure { display: inline-block; width: 280px; margin: 8px; padding: 8px; border: 1px dashed #888; break-inside: avoid; }
  img { width: 100%; }
  button { font-size: 18px; padding: 10px 28px; }
  @media print { button { display: none; } }
</style></head>
<body><p><button onclick="print()">In</button></p>${cards.join('')}</body></html>`);
});

router.get('/shop/:slug/manifest.json', async (req, res) => {
  const shop = await repo.publicBySlug(req.params.slug);
  if (!shop) return missing(res);
  res.type('application/manifest+json').send(JSON.stringify(manifest(shop)));
});

router.get('/shop/:slug/qr', async (req, res) => {
  const shop = await repo.publicBySlug(req.params.slug);
  if (!shop) return missing(res);
  res.type('html').send(qrPage(shop, shopLink(req, shop)));
});

router.get('/shop/:slug/qr.png', async (req, res) => {
  const shop = await repo.publicBySlug(req.params.slug);
  if (!shop) return missing(res);
  res.type('png').send(await QRCode.toBuffer(shopLink(req, shop), { width: 840, margin: 2, errorCorrectionLevel: 'M' }));
});

router.get('/shop/:slug', async (req, res) => {
  const shop = await repo.publicBySlug(req.params.slug);
  if (!shop) return missing(res);
  if (!fs.existsSync(SHOP_APP)) return res.status(503).type('text').send('Chưa dựng bản web: chạy scripts/build-web.sh.');
  res.type('html').send(renderShopPage(await fs.promises.readFile(SHOP_APP, 'utf8'), shop));
});

module.exports = { router, renderShopPage };
