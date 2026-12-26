// Kiểm dữ liệu gửi lên, dùng chung cho các route của quán cơm.
const { AppError } = require('../errors');

function fail(field, message) {
  throw new AppError(400, 'VALIDATION_FAILED', message, { fields: { [field]: message } });
}
const isInt = (v, min, max) => Number.isInteger(v) && v >= min && v <= max;

function object(value, allowed, field) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) fail(field, 'Dữ liệu không đúng dạng.');
  const unknown = Object.keys(value).find((k) => !allowed.includes(k));
  if (unknown) fail(unknown, `Không nhận ô "${unknown}".`);
  return value;
}
function text(v, field, max = 200) {
  if (typeof v !== 'string' || !v.trim() || v.trim().length > max) fail(field, `Ô "${field}" cần chữ, tối đa ${max} ký tự.`);
  return v.trim();
}
const optionalText = (v, field) => (v === undefined || v === null || v === '' ? null : text(v, field));
function money(v, field) {
  if (!isInt(v, 0, 100_000_000)) fail(field, 'Số tiền phải là số nguyên đồng, không âm.');
  return v;
}
function id(v, field) {
  const n = typeof v === 'string' ? Number(v) : v;
  if (!isInt(n, 1, Number.MAX_SAFE_INTEGER)) fail(field, 'Mã số không hợp lệ.');
  return n;
}
// Số điện thoại Việt Nam 10 số, bỏ khoảng trắng và dấu chấm.
function phone(value) {
  const digits = typeof value === 'string' ? value.replace(/[\s.]/g, '') : '';
  if (!/^0\d{9}$/.test(digits)) fail('phone', 'Số điện thoại gồm 10 số, bắt đầu bằng 0.');
  return digits;
}

// Người mua nợ: bắt buộc tên và số điện thoại.
const debtor = (body) => ({ name: text(body.customer_name, 'customer_name', 60), phone: phone(body.phone) });

// Số điện thoại tích điểm (không bắt buộc) và có đổi điểm không.
function reward(body) {
  if (body.redeem !== undefined && typeof body.redeem !== 'boolean') fail('redeem', 'redeem phải là true hoặc false.');
  return { phone: body.phone === undefined || body.phone === null || body.phone === '' ? null : phone(body.phone), redeem: body.redeem === true };
}

function day(value) {
  const v = value ?? new Date(Date.now() + 7 * 3600 * 1000).toISOString().slice(0, 10);
  const parsed = new Date(`${v}T00:00:00Z`);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(v) || Number.isNaN(parsed.getTime()) || !parsed.toISOString().startsWith(v)) {
    fail('date', 'Ngày phải có dạng YYYY-MM-DD.');
  }
  return v;
}

function period(value) {
  const v = value ?? 'day';
  if (!['day', 'week', 'month', 'year'].includes(v)) fail('period', 'Kỳ phải là day, week, month hoặc year.');
  return v;
}

module.exports = { fail, isInt, object, text, optionalText, money, id, phone, debtor, day, period, reward };
