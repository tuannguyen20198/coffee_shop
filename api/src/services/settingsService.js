// Quán có đang nhận đơn online không (hàm thuần, tính theo giờ Việt Nam).
function acceptingOnline({ online_mode, open_time, close_time }, now) {
  if (online_mode !== 'auto') return online_mode === 'open';
  const time = new Date(now.getTime() + 7 * 3600_000).toISOString().slice(11, 16);
  return time >= open_time && time < close_time;
}

module.exports = { acceptingOnline };
