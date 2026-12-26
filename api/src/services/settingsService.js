// Quán có đang nhận đơn online không (hàm thuần, tính theo giờ Việt Nam).
function acceptingOnline({ online_mode, open_time, close_time }, now) {
  if (online_mode !== 'auto') return online_mode === 'open';
  const time = new Date(now.getTime() + 7 * 3600_000).toISOString().slice(11, 16);
  return time >= open_time && time < close_time;
}

const toMinutes = (hhmm) => Number(hhmm.slice(0, 2)) * 60 + Number(hhmm.slice(3));
const vnMinutes = (now) => toMinutes(new Date(now.getTime() + 7 * 3600_000).toISOString().slice(11, 16));
const toTime = (m) => `${String(Math.floor(m / 60)).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;

// Khoảng giờ lấy trong hôm nay: theo giờ mở cửa; chế độ luôn nhận thì tới hết ngày.
function pickupRange({ online_mode, open_time, close_time }) {
  if (online_mode === 'closed') return null;
  return online_mode === 'open' ? [0, 24 * 60 - 1] : [toMinutes(open_time), toMinutes(close_time)];
}

// Các giờ khách chọn được: mỗi 15 phút, cách hiện tại ít nhất 15 phút.
function pickupSlots(settings, now) {
  const range = pickupRange(settings);
  if (!range) return [];
  const slots = [];
  for (let m = Math.ceil(Math.max(vnMinutes(now) + 15, range[0]) / 15) * 15; m <= range[1]; m += 15) slots.push(toTime(m));
  return slots;
}

// Kiểm lại lúc đặt: khách điền form lâu vẫn nhận, miễn giờ lấy chưa qua.
function pickupAllowed(settings, now, time) {
  const range = pickupRange(settings);
  const m = toMinutes(time);
  return Boolean(range) && m >= vnMinutes(now) && m >= range[0] && m <= range[1];
}

// Phí giao theo tiền món đã trừ giảm giá.
function deliveryFee({ delivery_fee, free_delivery_from }, foodTotal) {
  return free_delivery_from !== null && foodTotal >= free_delivery_from ? 0 : delivery_fee;
}

module.exports = { acceptingOnline, pickupSlots, pickupAllowed, deliveryFee };
