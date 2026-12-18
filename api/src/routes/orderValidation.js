// Kiểm dữ liệu app gửi lên cho tạm tính (việc 8) và đặt đơn (việc 9).
// Chỉ kiểm hình dạng (kiểu, độ dài, khoảng giá trị). Luật cần thực đơn hay database (món còn bán,
// tùy chọn thuộc món, giờ mở cửa, voucher, điểm) nằm ở services/.
const { validationFailed } = require('../errors');

const MAX_LINES = 50;
const MIN_QUANTITY = 1;
const MAX_QUANTITY = 20;
const MAX_NOTE_LENGTH = 200;
const MAX_POINTS = 1_000_000;
const REQUEST_ID_PATTERN = /^[A-Za-z0-9_-]{8,100}$/;
const VOUCHER_PATTERN = /^[A-Za-z0-9_-]{1,32}$/;
// ISO 8601 bắt buộc có múi giờ: 2026-12-18T07:30:00+07:00 hoặc ...Z
const ISO_WITH_ZONE = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.\d{1,3})?)?(Z|[+-]\d{2}:\d{2})$/;

const QUOTE_FIELDS = ['items', 'voucher_code', 'points_to_use'];
const ORDER_FIELDS = ['request_id', 'items', 'pickup_at', 'payment_method', 'voucher_code', 'points_to_use', 'note'];
const ITEM_FIELDS = ['product_id', 'option_ids', 'quantity'];

const isPositiveId = (v) => Number.isSafeInteger(v) && v > 0;
const isPlainObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);

function rejectUnknownFields(obj, allowed, prefix, fields) {
  for (const key of Object.keys(obj)) {
    if (allowed.includes(key)) continue;
    fields[prefix + key] = /price|total|discount|amount/i.test(key)
      ? 'App không gửi giá hay tiền; server tự tính từ thực đơn.'
      : 'Server không nhận ô này.';
  }
}

function checkItems(items, fields) {
  if (!Array.isArray(items) || items.length === 0) {
    fields.items = 'Giỏ hàng phải có ít nhất 1 món.';
    return [];
  }
  if (items.length > MAX_LINES) {
    fields.items = `Giỏ hàng có tối đa ${MAX_LINES} dòng món.`;
    return [];
  }
  const result = [];
  const seen = new Set();
  items.forEach((item, i) => {
    const p = `items[${i}].`;
    if (!isPlainObject(item)) {
      fields[`items[${i}]`] = 'Mỗi món phải là một object.';
      return;
    }
    rejectUnknownFields(item, ITEM_FIELDS, p, fields);
    let ok = true;
    if (!isPositiveId(item.product_id)) {
      fields[p + 'product_id'] = 'Mã món phải là số nguyên dương.';
      ok = false;
    }
    const optionIds = item.option_ids === undefined ? [] : item.option_ids;
    if (!Array.isArray(optionIds) || !optionIds.every(isPositiveId)) {
      fields[p + 'option_ids'] = 'Tùy chọn phải là danh sách mã số nguyên dương.';
      ok = false;
    } else if (new Set(optionIds).size !== optionIds.length) {
      fields[p + 'option_ids'] = 'Tùy chọn bị lặp.';
      ok = false;
    }
    if (!Number.isInteger(item.quantity) || item.quantity < MIN_QUANTITY || item.quantity > MAX_QUANTITY) {
      fields[p + 'quantity'] = `Số lượng mỗi món từ ${MIN_QUANTITY} đến ${MAX_QUANTITY}.`;
      ok = false;
    }
    if (!ok) return;
    const sortedOptions = [...optionIds].sort((a, b) => a - b);
    // Cùng món, cùng tùy chọn ở hai dòng thì phải gộp lại, để không lách được giới hạn 20.
    const key = `${item.product_id}:${sortedOptions.join(',')}`;
    if (seen.has(key)) {
      fields[p + 'product_id'] = 'Món này (cùng tùy chọn) bị lặp, gộp số lượng vào một dòng.';
      return;
    }
    seen.add(key);
    result.push({ product_id: item.product_id, option_ids: sortedOptions, quantity: item.quantity });
  });
  return result;
}

function checkVoucherCode(value, fields) {
  if (value === undefined || value === null) return null;
  if (typeof value !== 'string') {
    fields.voucher_code = 'Mã giảm giá phải là chữ.';
    return null;
  }
  const code = value.trim();
  if (code === '') return null;
  if (!VOUCHER_PATTERN.test(code)) {
    fields.voucher_code = 'Mã giảm giá chỉ gồm chữ, số, gạch ngang, tối đa 32 ký tự.';
    return null;
  }
  return code.toUpperCase();
}

function checkPoints(value, fields) {
  if (value === undefined || value === null) return 0;
  if (!Number.isInteger(value) || value < 0 || value > MAX_POINTS) {
    fields.points_to_use = 'Số điểm dùng phải là số nguyên từ 0 trở lên.';
    return 0;
  }
  return value;
}

// Giờ có thật (không nhận 31/02, 25:00) và có múi giờ.
function parseIsoWithZone(value) {
  if (typeof value !== 'string') return null;
  const m = ISO_WITH_ZONE.exec(value);
  if (!m) return null;
  const [, y, mo, d, h, mi, s = '0', zone] = m;
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return null;
  // So lại ngày giờ theo múi giờ gửi lên để bắt ngày không có thật.
  const offsetMin = zone === 'Z' ? 0 : (zone[0] === '-' ? -1 : 1) * (Number(zone.slice(1, 3)) * 60 + Number(zone.slice(4, 6)));
  const local = new Date(date.getTime() + offsetMin * 60_000);
  const same =
    local.getUTCFullYear() === Number(y) && local.getUTCMonth() + 1 === Number(mo) && local.getUTCDate() === Number(d) &&
    local.getUTCHours() === Number(h) && local.getUTCMinutes() === Number(mi) && local.getUTCSeconds() === Number(s);
  return same ? date : null;
}

function checkRequestId(body, headers, fields) {
  const header = headers['idempotency-key'];
  const fromBody = body.request_id;
  if (fromBody !== undefined && (typeof fromBody !== 'string' || !REQUEST_ID_PATTERN.test(fromBody))) {
    fields.request_id = 'Mã yêu cầu dài 8–100 ký tự, chỉ gồm chữ, số, gạch ngang.';
    return null;
  }
  if (header !== undefined && !REQUEST_ID_PATTERN.test(header)) {
    fields['Idempotency-Key'] = 'Mã yêu cầu dài 8–100 ký tự, chỉ gồm chữ, số, gạch ngang.';
    return null;
  }
  if (header !== undefined && fromBody !== undefined && header !== fromBody) {
    fields.request_id = 'Idempotency-Key và request_id phải giống nhau.';
    return null;
  }
  const value = header ?? fromBody;
  if (value === undefined) {
    fields.request_id = 'Thiếu mã yêu cầu (header Idempotency-Key hoặc ô request_id).';
    return null;
  }
  return value;
}

// Việc 8: { items, voucher_code?, points_to_use? }
function parseQuoteInput(body) {
  const fields = {};
  if (!isPlainObject(body)) throw validationFailed({ body: 'Dữ liệu gửi lên phải là JSON object.' });
  rejectUnknownFields(body, QUOTE_FIELDS, '', fields);
  const input = {
    items: checkItems(body.items, fields),
    voucherCode: checkVoucherCode(body.voucher_code, fields),
    pointsToUse: checkPoints(body.points_to_use, fields),
  };
  if (Object.keys(fields).length > 0) throw validationFailed(fields);
  return input;
}

// Việc 9: như việc 8, thêm mã yêu cầu, pickup_at, payment_method, note?
function parseOrderInput(body, headers) {
  const fields = {};
  if (!isPlainObject(body)) throw validationFailed({ body: 'Dữ liệu gửi lên phải là JSON object.' });
  rejectUnknownFields(body, ORDER_FIELDS, '', fields);

  const requestId = checkRequestId(body, headers, fields);
  const items = checkItems(body.items, fields);

  const pickupAt = parseIsoWithZone(body.pickup_at);
  if (!pickupAt) fields.pickup_at = 'Giờ lấy phải theo ISO 8601 có múi giờ, ví dụ 2026-12-18T07:30:00+07:00.';

  if (body.payment_method !== 'cash' && body.payment_method !== 'vietqr') {
    fields.payment_method = 'Cách trả tiền là "cash" hoặc "vietqr".';
  }

  let note = null;
  if (body.note !== undefined && body.note !== null) {
    if (typeof body.note !== 'string') fields.note = 'Ghi chú phải là chữ.';
    else if (body.note.trim().length > MAX_NOTE_LENGTH) fields.note = `Ghi chú tối đa ${MAX_NOTE_LENGTH} ký tự.`;
    else note = body.note.trim() || null;
  }

  const input = {
    requestId,
    items,
    pickupAt,
    paymentMethod: body.payment_method,
    voucherCode: checkVoucherCode(body.voucher_code, fields),
    pointsToUse: checkPoints(body.points_to_use, fields),
    note,
  };
  if (Object.keys(fields).length > 0) throw validationFailed(fields);
  return input;
}

// Mã đơn trên đường dẫn. Sai dạng thì coi như không có đơn (404), không báo 400, để không lộ cách đặt mã.
const ORDER_CODE_PATTERN = /^[A-Za-z0-9-]{1,30}$/;
function isOrderCode(value) {
  return ORDER_CODE_PATTERN.test(value);
}

// Hủy, giao: không nhận dữ liệu gì; gửi kèm ô nào thì báo.
function parseEmptyBody(body) {
  if (body === undefined || body === null) return;
  if (!isPlainObject(body)) throw validationFailed({ body: 'Dữ liệu gửi lên phải là JSON object.' });
  const fields = {};
  rejectUnknownFields(body, [], '', fields);
  if (Object.keys(fields).length > 0) throw validationFailed(fields);
}

// Việc 22: { status: "preparing" | "ready" }
function parseStatusInput(body) {
  if (!isPlainObject(body)) throw validationFailed({ status: 'Thiếu trạng thái mới.' });
  const fields = {};
  rejectUnknownFields(body, ['status'], '', fields);
  if (body.status !== 'preparing' && body.status !== 'ready') {
    fields.status = 'Trạng thái mới là "preparing" (đang pha) hoặc "ready" (xong).';
  }
  if (Object.keys(fields).length > 0) throw validationFailed(fields);
  return body.status;
}

module.exports = {
  parseQuoteInput, parseOrderInput, parseIsoWithZone, isOrderCode, parseEmptyBody, parseStatusInput, MAX_QUANTITY,
};
