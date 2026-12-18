// Giờ trả cho app: ISO 8601 theo giờ Việt Nam, ví dụ 2026-12-18T07:30:00+07:00.
function toVnIso(date) {
  if (!date) return null;
  const vn = new Date(date.getTime() + 7 * 3600_000);
  return vn.toISOString().slice(0, 19) + '+07:00';
}

module.exports = { toVnIso };
