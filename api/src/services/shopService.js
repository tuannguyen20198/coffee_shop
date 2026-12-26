// Request đang làm cho quán nào, và người gọi là gì ở quán đó.
const db = require('../repositories/db');
const repo = require('../repositories/shopRepository');
const { AppError } = require('../errors');

const DEFAULT_SHOP = 1; // chưa nêu quán (app và web hiện tại): quán đầu tiên

async function contextFor(slug) {
  if (!slug) return { shopId: DEFAULT_SHOP, chosen: false };
  const shop = await repo.findBySlug(slug);
  if (!shop) throw new AppError(404, 'SHOP_NOT_FOUND', 'Không có quán này.');
  return { shopId: shop.id, chosen: true };
}

// Vai trò theo quán, không theo tài khoản. Không nêu quán mà chỉ làm ở đúng một quán thì là quán đó.
// Quán máy khách nêu chỉ được tính khi người đó thật sự là thành viên; không thì chỉ là khách.
async function roleFor(userId) {
  const store = db.currentShop();
  const memberships = await repo.membershipsOf(userId);
  let member = memberships.find((m) => m.shop_id === store.shopId);
  if (!member && !store.chosen && memberships.length === 1) {
    [member] = memberships;
    store.shopId = member.shop_id;
  }
  return member?.role ?? 'customer';
}

const locked = () => new AppError(403, 'SHOP_LOCKED', 'Quán đang bị tạm khóa. Liên hệ bên quản lý phần mềm.');

// Quán đang chọn bị khóa thì quầy và trang đặt món của quán đó ngừng.
async function assertOpen() {
  if ((await repo.statusOf(db.currentShop().shopId)) === 'locked') throw locked();
}

const withRole = async (user) => ({ ...user, role: await roleFor(user.id) });

module.exports = { assertOpen, contextFor, roleFor, withRole, membershipsOf: repo.membershipsOf };
