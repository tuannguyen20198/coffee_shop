// Hàm thuần: so dữ liệu trước và sau thành các dòng tiếng Việt { label, before, after }.
const LABELS = {
  name: 'Tên', price: 'Giá', fee: 'Phí giao khu', is_hidden: 'Đang ẩn', daily_limit: 'Số suất mỗi ngày',
  earns_point: 'Được tích điểm', sold_out: 'Hết hôm nay', combo_items: 'Món trong combo',
  code: 'Mã', discount_type: 'Loại giảm', discount_value: 'Mức giảm', min_total: 'Đơn tối thiểu',
  starts_on: 'Từ ngày', ends_on: 'Đến ngày', from_time: 'Từ giờ', to_time: 'Đến giờ', max_uses: 'Số lượt', is_active: 'Đang bật',
  open_time: 'Giờ mở cửa', close_time: 'Giờ đóng cửa', online_mode: 'Đơn online', qr_image_url: 'Ảnh QR',
  delivery_enabled: 'Giao tận nơi', delivery_fee: 'Phí giao', free_delivery_from: 'Miễn phí giao từ', loyalty_enabled: 'Tích điểm',
  role: 'Vai trò', permissions: 'Quyền', time_in: 'Giờ vào', time_out: 'Giờ ra', balance: 'Còn nợ',
  unit: 'Đơn vị', stock: 'Tồn kho', low_stock: 'Báo sắp hết', recipe: 'Định mức',
  counted_transfer: 'Tiền chuyển khoản đếm được',
  category: 'Loại chi', amount: 'Số tiền', spent_on: 'Ngày chi', note: 'Ghi chú',
};
const MONEY = new Set(['price', 'fee', 'min_total', 'delivery_fee', 'free_delivery_from', 'balance', 'amount', 'counted_transfer']);
const WORDS = {
  auto: 'theo giờ mở cửa', open: 'luôn nhận', closed: 'tạm đóng', owner: 'chủ quán', staff: 'nhân viên', customer: 'khách',
  percent: 'phần trăm', ingredient: 'nguyên liệu', electric: 'điện', water: 'nước', rent: 'thuê mặt bằng', salary: 'lương',
  packaging: 'bao bì', other: 'phát sinh',
};

function show(key, value) {
  if (value === undefined || value === null || value === '' || (Array.isArray(value) && value.length === 0)) return '—';
  if (typeof value === 'boolean') return value ? 'Có' : 'Không';
  if (Array.isArray(value)) return value.join(', ');
  if (MONEY.has(key)) return `${Number(value).toLocaleString('vi-VN')} đ`;
  if (key === 'discount_type' && value === 'amount') return 'số tiền';
  if (['online_mode', 'role', 'discount_type', 'category'].includes(key)) return WORDS[value] ?? String(value);
  return String(value);
}

// Chỉ các ô có tên tiếng Việt và thật sự khác nhau. Thêm mới: before là null.
function changes(before, after) {
  if (!before && !after) return [];
  return Object.keys(LABELS)
    .filter((key) => (after ?? before)[key] !== undefined)
    .map((key) => ({ label: LABELS[key], before: show(key, before?.[key]), after: show(key, after?.[key]) }))
    .filter((c) => c.before !== c.after);
}

module.exports = { changes };
