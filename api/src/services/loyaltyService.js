// Tích điểm: mỗi phần cơm 1 điểm, đủ 10 điểm được giảm bằng giá một phần. Server tính, app chỉ hiện.
const { AppError } = require('../errors');
const repo = require('../repositories/loyaltyRepository');
const settingsRepo = require('../repositories/settingsRepository');

const NEEDED = 10;

// Hàm thuần: giá một phần trong đơn (chọn phần rẻ nhất). lines: [{ unit_price, points }].
function portionPrice(lines) {
  const prices = lines.filter((l) => l.points > 0).map((l) => Math.floor(l.unit_price / l.points));
  return prices.length ? Math.min(...prices) : 0;
}

const reject = (message) => new AppError(409, 'REWARD_UNAVAILABLE', message);

// Số tiền giảm thêm khi đổi điểm. remaining: tiền còn phải trả sau mã giảm giá.
async function reward(client, { phone, lines, remaining }) {
  if (!(await settingsRepo.get(client)).loyalty_enabled) throw reject('Quán chưa bật tích điểm.');
  if (!phone) throw reject('Nhập số điện thoại của khách để đổi điểm.');
  const points = await repo.balance(phone, client);
  if (points < NEEDED) throw reject(`Khách mới có ${points} điểm, cần ${NEEDED} điểm.`);
  const amount = Math.min(portionPrice(lines), remaining);
  if (amount <= 0) throw reject('Đơn chưa có phần cơm để tặng.');
  return amount;
}

async function lookup(phone) {
  const { loyalty_enabled: enabled } = await settingsRepo.get();
  return { phone, enabled, points: await repo.balance(phone), needed: NEEDED };
}

module.exports = { NEEDED, portionPrice, reward, lookup };
