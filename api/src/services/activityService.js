// Nhật ký hoạt động: soạn câu tiếng Việt cho từng việc và gộp ba nguồn theo thời gian.
const repo = require('../repositories/activityRepository');
const { changes: diff } = require('./auditDiff');

const vnd = (n) => `${Number(n).toLocaleString('vi-VN')} đ`;

// Sửa món / topping: ghi đúng những gì đã đổi. Không đổi gì thì trả mảng rỗng.
function itemChanges(label, before, after) {
  const out = [];
  if (before.price !== after.price) {
    out.push({ kind: 'price', message: `Đổi giá ${label} ${after.name}: ${vnd(before.price)} → ${vnd(after.price)}` });
  }
  if (before.name !== after.name) out.push({ kind: 'menu', message: `Đổi tên ${label} "${before.name}" → "${after.name}"` });
  if (before.is_hidden !== after.is_hidden) {
    out.push({ kind: 'menu', message: `${after.is_hidden ? 'Ẩn' : 'Bán lại'} ${label} ${after.name}` });
  }
  if (before.daily_limit !== after.daily_limit) {
    const show = (n) => (n === null ? 'không giới hạn' : n);
    out.push({ kind: 'menu', message: `Đổi số suất mỗi ngày ${after.name}: ${show(before.daily_limit)} → ${show(after.daily_limit)}` });
  }
  if (before.earns_point !== after.earns_point) {
    out.push({ kind: 'menu', message: `${after.earns_point ? 'Bật' : 'Tắt'} tích điểm cho ${label} ${after.name}` });
  }
  return out;
}

const itemAdded = (label, row) => `Thêm ${label} ${row.name}, giá ${vnd(row.price)}`;

function discountAdded(d) {
  const value = d.discount_type === 'percent' ? `${d.discount_value}%` : vnd(d.discount_value);
  return `Tạo mã giảm giá ${d.code} (giảm ${value})`;
}

const MODES = { auto: 'theo giờ mở cửa', open: 'luôn nhận', closed: 'tạm đóng' };

function settingsChanges(before, after) {
  const out = [];
  if (before.open_time !== after.open_time || before.close_time !== after.close_time) {
    out.push(`Đổi giờ mở cửa: ${before.open_time}–${before.close_time} → ${after.open_time}–${after.close_time}`);
  }
  if (before.online_mode !== after.online_mode) {
    out.push(`Đơn online: ${MODES[before.online_mode]} → ${MODES[after.online_mode]}`);
  }
  // Ảnh QR là nơi tiền chuyển tới: đổi là phải thấy.
  if (before.qr_image_url !== after.qr_image_url) out.push('Đổi ảnh QR ngân hàng');
  if (before.delivery_enabled !== after.delivery_enabled) {
    out.push(after.delivery_enabled ? 'Bật giao tận nơi' : 'Tắt giao tận nơi');
  }
  if (before.delivery_fee !== after.delivery_fee) {
    out.push(`Đổi phí giao: ${vnd(before.delivery_fee)} → ${vnd(after.delivery_fee)}`);
  }
  if (before.free_delivery_from !== after.free_delivery_from) {
    out.push(after.free_delivery_from === null ? 'Bỏ mức miễn phí giao'
      : `Miễn phí giao cho đơn từ ${vnd(after.free_delivery_from)}`);
  }
  if (before.loyalty_enabled !== after.loyalty_enabled) out.push(after.loyalty_enabled ? 'Bật tích điểm' : 'Tắt tích điểm');
  return out;
}

async function list(day) {
  const [cancelled, removed, changes] = await Promise.all([repo.cancelled(day), repo.removedItems(day), repo.changes(day)]);
  const entries = [
    ...cancelled.map((c) => ({
      ...c,
      kind: 'cancel',
      message: `Hủy đơn ${c.order_code} (${vnd(c.total)}${c.was_paid ? ', đã thu tiền' : ''}). Lý do: ${c.cancel_reason}`,
    })),
    ...removed.map((r) => ({
      ...r,
      kind: 'remove',
      message: `Bỏ ${r.quantity} × ${r.product_name} (${vnd(r.line_total)}) khỏi ${r.table_name ?? r.order_code}`
        + (r.served ? ', món đã bưng ra' : ''),
    })),
    ...changes,
  ];
  return entries
    .sort((a, b) => b.at - a.at)
    .map(({ time, actor, kind, message, before, after }) => ({
      time, actor: actor ?? 'Không rõ', kind, message, changes: diff(before, after),
    }));
}

module.exports = { vnd, itemChanges, itemAdded, discountAdded, settingsChanges, list };
