// Đếm lượt trong một khung giờ trượt (ví dụ 5 lần / 15 phút), giữ trong bộ nhớ của server.
// Dùng cho giới hạn xin mã theo IP: bảng otp_codes không có cột IP và không được sửa schema.
// Giới hạn: tắt server là mất số đếm; chạy nhiều server thì mỗi server đếm riêng.
function createRateLimiter({ limit, windowMs, now = () => Date.now() }) {
  const hits = new Map(); // key → các mốc giờ (ms) đã được nhận, cũ trước

  // Bỏ hẳn những key không còn lượt nào trong khung, để bộ nhớ không phình mãi.
  function sweep(from) {
    for (const [key, list] of hits) if (list[list.length - 1] <= from) hits.delete(key);
  }

  // Nhận thêm một lượt nếu còn chỗ. Lượt bị từ chối không được tính.
  function hit(key) {
    const t = now();
    const from = t - windowMs;
    const list = (hits.get(key) || []).filter((x) => x > from);
    if (list.length >= limit) {
      hits.set(key, list);
      return { allowed: false, retryAfterSeconds: Math.max(1, Math.ceil((list[0] + windowMs - t) / 1000)) };
    }
    list.push(t);
    hits.set(key, list);
    if (hits.size > 10_000) sweep(from);
    return { allowed: true };
  }

  return { hit, reset: () => hits.clear() };
}

module.exports = { createRateLimiter };
