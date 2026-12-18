// Kiểm dữ liệu gửi lên khi đặt đơn — không cần database.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { parseOrderInput, parseQuoteInput, parseIsoWithZone } = require('../src/routes/orderValidation');

const good = () => ({
  request_id: 'abc-12345',
  items: [{ product_id: 4, option_ids: [31, 26, 28], quantity: 2 }],
  pickup_at: '2026-12-19T08:00:00+07:00',
  payment_method: 'cash',
});
const fields = (body, headers = {}) => {
  try { parseOrderInput(body, headers); return null; } catch (e) { return e.details.fields; }
};

test('dữ liệu đúng được chuẩn hóa', () => {
  const input = parseOrderInput({ ...good(), voucher_code: ' giam20k ', note: '  ít ngọt ' }, {});
  assert.equal(input.requestId, 'abc-12345');
  assert.deepEqual(input.items[0].option_ids, [26, 28, 31]);
  assert.equal(input.voucherCode, 'GIAM20K');
  assert.equal(input.note, 'ít ngọt');
  assert.equal(input.pointsToUse, 0);
});

test('số lượng chỉ từ 1 đến 20, là số nguyên', () => {
  for (const q of [0, 21, 1.5, '2', -1]) {
    const body = good();
    body.items[0].quantity = q;
    assert.ok(fields(body)['items[0].quantity'], `quantity = ${q} phải bị chặn`);
  }
  const body = good();
  body.items[0].quantity = 20;
  assert.equal(fields(body), null);
});

test('app gửi giá hay ô lạ → bị chặn', () => {
  const body = good();
  body.items[0].unit_price = 1000;
  body.total = 1;
  const f = fields(body);
  assert.match(f['items[0].unit_price'], /không gửi giá/);
  assert.match(f.total, /không gửi giá/);
});

test('thiếu hoặc sai ô bắt buộc', () => {
  const f = fields({});
  for (const k of ['request_id', 'items', 'pickup_at', 'payment_method']) assert.ok(f[k], k);
  assert.ok(fields({ ...good(), payment_method: 'card' }).payment_method);
  assert.ok(fields({ ...good(), pickup_at: '2026-12-19 08:00' }).pickup_at, 'thiếu múi giờ');
  assert.ok(fields({ ...good(), note: 'x'.repeat(201) }).note);
  assert.ok(fields({ ...good(), points_to_use: -1 }).points_to_use);
  assert.ok(fields({ ...good(), voucher_code: 'a b' }).voucher_code);
});

test('dòng món trùng (cùng món, cùng tùy chọn) phải gộp lại', () => {
  const body = good();
  body.items.push({ product_id: 4, option_ids: [28, 26, 31], quantity: 20 });
  assert.match(fields(body)['items[1].product_id'], /lặp/);
});

test('mã yêu cầu: header Idempotency-Key hoặc request_id, hai cái phải giống nhau', () => {
  const { request_id, ...noId } = good();
  assert.equal(parseOrderInput(noId, { 'idempotency-key': 'hdr-123456' }).requestId, 'hdr-123456');
  assert.ok(fields(noId).request_id);
  assert.ok(fields(good(), { 'idempotency-key': 'khac-123456' }).request_id);
  assert.ok(fields({ ...good(), request_id: 'ngan' }).request_id);
});

test('giờ không có thật bị chặn', () => {
  assert.equal(parseIsoWithZone('2026-02-30T08:00:00+07:00'), null);
  assert.equal(parseIsoWithZone('2026-12-19T25:00:00+07:00'), null);
  assert.ok(parseIsoWithZone('2026-12-19T08:00:00Z'));
});

test('tạm tính không nhận ô của đặt đơn', () => {
  assert.throws(() => parseQuoteInput({ items: good().items, pickup_at: 'x' }), (e) => Boolean(e.details.fields.pickup_at));
});
