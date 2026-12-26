// Cài đặt quán cơm: nhận đơn theo giờ / thủ công, phân quyền, ảnh QR đi theo thực đơn quầy.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { acceptingOnline } = require('../src/services/settingsService');
const { startServer, dbSkip, closeDb, exclusiveSales, newCustomer, auth } = require('./helpers');

after(closeDb);

test('nhận đơn theo giờ Việt Nam; mở / đóng thủ công thì bỏ qua giờ', () => {
  const s = { open_time: '05:00', close_time: '14:00', online_mode: 'auto' };
  const at = (vnTime) => new Date(`2026-12-26T${vnTime}:00+07:00`);
  assert.equal(acceptingOnline(s, at('04:59')), false);
  assert.equal(acceptingOnline(s, at('05:00')), true);
  assert.equal(acceptingOnline(s, at('13:59')), true);
  assert.equal(acceptingOnline(s, at('14:00')), false);
  assert.equal(acceptingOnline({ ...s, online_mode: 'open' }, at('20:00')), true);
  assert.equal(acceptingOnline({ ...s, online_mode: 'closed' }, at('10:00')), false);
});

test('chủ quán lưu cài đặt; nhân viên không được; dữ liệu sai bị từ chối', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  await exclusiveSales(t); // cài đặt là một dòng chung, file test khác cũng sửa
  const owner = auth(await newCustomer(0, 'owner'));
  const staff = auth(await newCustomer(0, 'staff'));
  const path = '/pos/admin/settings';
  const body = { open_time: '06:00', close_time: '13:00', online_mode: 'closed', qr_image_url: 'https://example.com/qr.png' };
  assert.equal((await call('GET', path, { headers: staff })).status, 403);
  assert.equal((await call('PUT', path, { body, headers: staff })).status, 403);
  for (const bad of [{ open_time: '6h' }, { close_time: '05:00' }, { online_mode: 'x' }, { qr_image_url: 'http://a.vn/qr.png' }]) {
    assert.equal((await call('PUT', path, { body: { ...body, ...bad }, headers: owner })).status, 400, JSON.stringify(bad));
  }
  const saved = await call('PUT', path, { body, headers: owner });
  assert.equal(saved.body.data.accepting_online, false, JSON.stringify(saved.body));
  assert.equal((await call('GET', path, { headers: owner })).body.data.open_time, '06:00');
  assert.equal((await call('GET', '/pos/menu', { headers: staff })).body.data.qr_image_url, body.qr_image_url);
});
