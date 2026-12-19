// Kiểm tham số lọc và sắp xếp trên đường dẫn (?category_id=2&sort=price).
// Chỉ nhận đúng những ô, những giá trị liệt kê dưới đây; ô lạ hoặc giá trị lạ → 400 VALIDATION_FAILED,
// `details.fields` ghi rõ từng ô sai bằng câu tiếng Việt. Không bao giờ ghép giá trị app gửi vào SQL.
const { AppError } = require('../errors');

// Việc 7 — thực đơn.
const MENU_SORTS = ['price', '-price', 'name', '-name'];
const MAX_SEARCH_LENGTH = 50;

// Việc 10 — lịch sử đơn. Đúng 5 trạng thái trong schema.sql; chỉ sắp xếp mới nhất trước.
const ORDER_STATUSES = ['placed', 'preparing', 'ready', 'picked_up', 'cancelled'];
const ORDER_SORTS = ['-created_at'];

// Chia trang lịch sử đơn: mặc định 20 đơn mỗi trang, tối đa 100.
const DEFAULT_PER_PAGE = 20;
const MAX_PER_PAGE = 100;
const MAX_PAGE = 100_000; // chặn số trang vô lý để phép nhân trang × số đơn không tràn
const PAGE_FIELDS = ['page', 'per_page'];

const POSITIVE_ID = /^[1-9]\d{0,15}$/;

// Chỉ sai ô chia trang thì câu báo nói về trang (sai đúng một ô: dùng luôn câu của ô đó);
// có ô lọc / sắp xếp sai thì giữ câu cũ.
function queryInvalid(fields) {
  const keys = Object.keys(fields);
  let message = 'Cách lọc hoặc sắp xếp chưa đúng.';
  if (keys.every((k) => PAGE_FIELDS.includes(k))) {
    message = keys.length === 1 ? fields[keys[0]] : 'Số trang hoặc số đơn mỗi trang chưa đúng.';
  }
  return new AppError(400, 'VALIDATION_FAILED', message, { fields });
}

// Số nguyên dương viết bằng chữ số (không nhận "1.5", "1e2", "+3", " 2").
function parsePositiveInt(value) {
  return POSITIVE_ID.test(value) ? Number(value) : null;
}

// Ô lạ thì báo; ô gửi hai lần (?sort=a&sort=b) cũng báo, vì không biết lấy giá trị nào.
function checkKeys(query, allowed, fields) {
  for (const [key, value] of Object.entries(query)) {
    if (!allowed.includes(key)) {
      fields[key] = `Không lọc hay sắp xếp được theo "${key}". Chỉ nhận: ${allowed.join(', ')}.`;
    } else if (typeof value !== 'string') {
      fields[key] = `Chỉ gửi "${key}" một lần.`;
    }
  }
}

// GET /menu?category_id=&q=&sort=
function parseMenuQuery(query = {}) {
  const fields = {};
  checkKeys(query, ['category_id', 'q', 'sort'], fields);
  const result = { categoryId: null, search: null, sort: null };

  if (typeof query.category_id === 'string' && !fields.category_id) {
    if (POSITIVE_ID.test(query.category_id)) result.categoryId = Number(query.category_id);
    else fields.category_id = 'Mã nhóm món phải là số nguyên dương, ví dụ category_id=2.';
  }

  if (typeof query.q === 'string' && !fields.q) {
    const q = query.q.trim();
    if (q.length > MAX_SEARCH_LENGTH) fields.q = `Từ tìm kiếm tối đa ${MAX_SEARCH_LENGTH} ký tự.`;
    else if (q !== '') result.search = q; // để trống = không tìm
  }

  if (typeof query.sort === 'string' && !fields.sort) {
    if (MENU_SORTS.includes(query.sort)) result.sort = query.sort;
    else fields.sort = `Không sắp xếp được theo "${query.sort}". Chỉ nhận: ${MENU_SORTS.join(', ')}.`;
  }

  if (Object.keys(fields).length > 0) throw queryInvalid(fields);
  return result;
}

// GET /orders?status=placed,preparing&sort=-created_at&page=2&per_page=20
function parseOrderListQuery(query = {}) {
  const fields = {};
  checkKeys(query, ['status', 'sort', ...PAGE_FIELDS], fields);
  const result = { statuses: null, page: 1, perPage: DEFAULT_PER_PAGE };

  if (typeof query.page === 'string' && !fields.page) {
    const page = parsePositiveInt(query.page);
    if (page === null || page > MAX_PAGE) fields.page = `Số trang là số nguyên từ 1 đến ${MAX_PAGE}, ví dụ page=2.`;
    else result.page = page;
  }

  if (typeof query.per_page === 'string' && !fields.per_page) {
    const perPage = parsePositiveInt(query.per_page);
    if (perPage === null) fields.per_page = `Số đơn mỗi trang là số nguyên từ 1 đến ${MAX_PER_PAGE}.`;
    else if (perPage > MAX_PER_PAGE) fields.per_page = `Mỗi trang tối đa ${MAX_PER_PAGE} đơn, bạn đang xin ${perPage}.`;
    else result.perPage = perPage;
  }

  if (typeof query.status === 'string' && !fields.status) {
    const statuses = [...new Set(query.status.split(',').map((s) => s.trim()))];
    const unknown = statuses.filter((s) => !ORDER_STATUSES.includes(s));
    if (unknown.length > 0) {
      fields.status = `Không có trạng thái "${unknown.join(', ')}". Chỉ nhận: ${ORDER_STATUSES.join(', ')} (nhiều trạng thái cách nhau dấu phẩy).`;
    } else {
      result.statuses = statuses;
    }
  }

  if (typeof query.sort === 'string' && !fields.sort && !ORDER_SORTS.includes(query.sort)) {
    fields.sort = `Không sắp xếp được theo "${query.sort}". Đơn chỉ xếp mới nhất trước: sort=-created_at.`;
  }

  if (Object.keys(fields).length > 0) throw queryInvalid(fields);
  return result;
}

module.exports = {
  parseMenuQuery, parseOrderListQuery, MENU_SORTS, ORDER_STATUSES, DEFAULT_PER_PAGE, MAX_PER_PAGE,
};
