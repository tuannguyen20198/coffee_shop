// Kiểm dữ liệu gửi lên cho các việc đăng nhập (1–4).
const { AppError, validationFailed } = require('../errors');

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const isPlainObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);

function onlyFields(body, allowed) {
  if (!isPlainObject(body)) throw validationFailed({ body: 'Dữ liệu gửi lên phải là JSON object.' });
  const fields = {};
  for (const key of Object.keys(body)) if (!allowed.includes(key)) fields[key] = 'Server không nhận ô này.';
  if (Object.keys(fields).length > 0) throw validationFailed(fields);
}

// Email sai định dạng có mã riêng EMAIL_INVALID (docs/api.md việc 1). Trả về chữ thường, bỏ khoảng trắng hai đầu.
function parseEmail(value) {
  const email = typeof value === 'string' ? value.trim().toLowerCase() : '';
  if (email.length > 254 || !EMAIL_PATTERN.test(email)) {
    throw new AppError(400, 'EMAIL_INVALID', 'Email không đúng định dạng.');
  }
  return email;
}

// Việc 1: email sai định dạng trả null (không báo lỗi), để câu trả lời luôn giống nhau.
function parseOtpRequest(body) {
  onlyFields(body, ['email']);
  try {
    return parseEmail(body.email);
  } catch {
    return null;
  }
}

// Mã là chuỗi đúng 6 chữ số (gửi số thì mất số 0 đầu, nên không nhận số).
function parseOtpVerify(body) {
  onlyFields(body, ['email', 'code']);
  const email = parseEmail(body.email);
  if (typeof body.code !== 'string' || !/^\d{6}$/.test(body.code)) {
    throw validationFailed({ code: 'Mã gồm đúng 6 chữ số.' });
  }
  return { email, code: body.code };
}

function parseRefreshToken(body) {
  onlyFields(body, ['refresh_token']);
  if (typeof body.refresh_token !== 'string' || !/^[A-Za-z0-9_-]{20,200}$/.test(body.refresh_token)) {
    throw validationFailed({ refresh_token: 'Thiếu hoặc sai refresh_token.' });
  }
  return body.refresh_token;
}

module.exports = { parseOtpRequest, parseOtpVerify, parseRefreshToken, parseEmail };
