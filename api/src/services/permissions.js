// Quyền theo chức năng của nhân viên. Chủ quán luôn đủ quyền.
const repo = require('../repositories/permissionRepository');

const PERMISSIONS = [
  ['sell', 'Bán hàng'],
  ['tables', 'Phục vụ bàn'],
  ['online', 'Đơn online'],
  ['kitchen', 'Bếp'],
  ['shift', 'Chốt ca'],
  ['debt_sell', 'Bán ghi nợ'],
  ['debt_collect', 'Sổ nợ, thu nợ'],
  ['cancel_order', 'Hủy đơn đã bán'],
  ['remove_served', 'Bỏ món đã bưng ra'],
  ['reports', 'Xem doanh thu'],
  ['stock', 'Kho, chi phí, lợi nhuận'],
  ['menu', 'Thực đơn, giá, giảm giá'],
  ['customers', 'Khách hàng'],
  ['settings', 'Cài đặt, ảnh QR, khu giao, bàn'],
].map(([key, label]) => ({ key, label }));

const KEYS = PERMISSIONS.map((p) => p.key);
const label = (key) => PERMISSIONS.find((p) => p.key === key)?.label ?? key;
// Nhân viên mới: chỉ việc hằng ngày.
const NEW_STAFF = ['sell', 'tables', 'online', 'kitchen', 'shift'];

async function permissionsOf(user) {
  if (user.role === 'owner') return KEYS;
  return user.role === 'staff' ? repo.list(user.id) : [];
}
const allowed = async (user, ...any) => (await permissionsOf(user)).some((p) => any.includes(p));

module.exports = { PERMISSIONS, KEYS, NEW_STAFF, label, permissionsOf, allowed };
