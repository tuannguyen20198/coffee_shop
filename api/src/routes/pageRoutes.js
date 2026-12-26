// Trang web ngoài API: giới thiệu phần mềm, và trang đặt món riêng của từng quán (/shop/<slug>).
const fs = require('node:fs');
const path = require('node:path');
const express = require('express');
const repo = require('../repositories/shopRepository');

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

const router = express.Router();

const missing = (res) => res.status(404).type('html').send('<!doctype html><meta charset="utf-8"><title>Không có quán này</title><p>Không có quán này.</p>');

router.get('/', (req, res) => res.sendFile(HOME));

router.get('/shop/:slug/manifest.json', async (req, res) => {
  const shop = await repo.publicBySlug(req.params.slug);
  if (!shop) return missing(res);
  res.type('application/manifest+json').send(JSON.stringify(manifest(shop)));
});

router.get('/shop/:slug', async (req, res) => {
  const shop = await repo.publicBySlug(req.params.slug);
  if (!shop) return missing(res);
  if (!fs.existsSync(SHOP_APP)) return res.status(503).type('text').send('Chưa dựng bản web: chạy scripts/build-web.sh.');
  res.type('html').send(renderShopPage(await fs.promises.readFile(SHOP_APP, 'utf8'), shop));
});

module.exports = { router, renderShopPage };
