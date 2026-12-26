// Trang giới thiệu và trang riêng của quán.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { randomUUID } = require('node:crypto');
const db = require('../src/repositories/db');
const { renderShopPage } = require('../src/routes/pageRoutes');
const { startServer, dbSkip, closeDb } = require('./helpers');

after(closeDb);

test('trang của quán mang tên, màu, manifest riêng; tên có ký tự lạ không chèn được mã', () => {
  const template = fs.readFileSync(path.join(__dirname, '..', '..', 'app', 'web', 'index.html'), 'utf8');
  const html = renderShopPage(template, { name: '<script>x</script> "$&', slug: 'quan-a', color: '#112233' });
  assert.doesNotMatch(html, /<script>x/);
  assert.match(html, /<title>&#60;script&#62;x/);
  assert.match(html, /theme-color" content="#112233"/);
  assert.match(html, /href="shop\/quan-a\/manifest.json"/);
});

test('/ là trang giới thiệu; mỗi quán một manifest; quán không có thì 404', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const origin = call.wsBase.replace(/^ws/, 'http').replace('/api/v1', '');
  const home = await fetch(origin + '/');
  assert.equal(home.status, 200);
  assert.match(await home.text(), /Đăng ký hoặc đăng nhập/);

  const slug = `trang-${randomUUID().slice(0, 8)}`;
  await db.query('INSERT INTO shops (name, slug, color) VALUES ($1, $2, $3)', ['Cơm Trang', slug, '#445566']);
  const manifest = await (await fetch(`${origin}/shop/${slug}/manifest.json`)).json();
  assert.equal(manifest.name, 'Cơm Trang');
  assert.equal(manifest.start_url, `/shop/${slug}`);
  assert.equal(manifest.theme_color, '#445566');
  const poster = await (await fetch(`${origin}/shop/${slug}/qr`)).text();
  assert.match(poster, /Quét để gọi món/);
  assert.ok(poster.includes(`${origin}/shop/${slug}<`));
  const image = await fetch(`${origin}/shop/${slug}/qr.png`);
  assert.equal(image.headers.get('content-type'), 'image/png');
  assert.equal(Buffer.from(await image.arrayBuffer()).subarray(1, 4).toString(), 'PNG');
  assert.equal((await fetch(`${origin}/shop/khong-co-quan/qr.png`)).status, 404);
  assert.equal((await fetch(`${origin}/shop/khong-co-quan`)).status, 404);
  assert.equal((await fetch(`${origin}/shop/khong-co-quan/manifest.json`)).status, 404);
});
