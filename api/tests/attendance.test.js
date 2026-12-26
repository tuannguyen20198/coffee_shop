// Chấm công: vào ca, ra ca không bị đôi; chủ quán xem và sửa.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const { startServer, dbSkip, closeDb, newCustomer, auth } = require('./helpers');

after(closeDb);

test('vào ca → ra ca → chủ quán sửa giờ và xem tổng', { skip: dbSkip }, async (t) => {
  const call = await startServer(t);
  const owner = auth(await newCustomer(0, 'owner'));
  const staffId = await newCustomer(0, 'staff');
  const staff = auth(staffId);
  const post = (path, headers = staff) => call('POST', path, { body: {}, headers });
  const email = async () => (await call('GET', '/me', { headers: staff })).body.data.email;

  assert.equal((await post('/pos/attendance/in')).body.data.open !== null, true);
  assert.equal((await post('/pos/attendance/in')).body.data.today.length, 1); // bấm hai lần
  const out = (await post('/pos/attendance/out')).body.data;
  assert.equal(out.open, null);
  assert.equal(out.today.length, 1);
  assert.equal((await post('/pos/attendance/out')).status, 200);

  const entry = out.today[0];
  const fix = (body, headers = owner) => call('PATCH', `/pos/admin/attendance/${entry.id}`, { body, headers });
  assert.equal((await fix({ time_in: '05:00', time_out: '13:30' }, staff)).status, 403);
  assert.equal((await fix({ time_in: '10:00', time_out: '09:00' })).status, 400);
  assert.equal((await fix({ time_in: '05:00', time_out: '13:30' })).status, 200);

  const mine = await email();
  const report = (await call('GET', '/pos/admin/attendance?period=month', { headers: owner })).body.data;
  const me = report.find((p) => p.email === mine);
  assert.equal(me.minutes, 510, JSON.stringify(me));
  assert.equal(me.entries[0].time_out, '13:30');
  assert.equal((await call('GET', '/pos/admin/attendance', { headers: staff })).status, 403);
});
