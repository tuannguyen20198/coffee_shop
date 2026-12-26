// Đăng ký quán mới: quán, chủ quán, menu mẫu và vài bàn, tất cả trong một giao dịch.
const db = require('../repositories/db');
const { membershipsOf } = require('../repositories/shopRepository');
const activityRepo = require('../repositories/activityRepository');
const { AppError } = require('../errors');

// Đường dẫn không cho quán dùng, để khỏi trùng địa chỉ của hệ thống.
const RESERVED = ['admin', 'api', 'docs', 'quan', 'shop', 'app', 'dang-ky', 'dang-nhap', 'super-admin'];

// Giá chỉ là gợi ý để quán bán thử ngay, chủ quán sửa trong Thực đơn.
const SAMPLE_MENU = [
  { category: 'Cơm', earnsPoint: true, products: [['Cơm sườn', 35000], ['Cơm sườn bì chả', 45000]] },
  { category: 'Món thêm', earnsPoint: false, products: [['Canh', 10000]] },
  { category: 'Nước', earnsPoint: false, products: [['Trà đá', 5000]] },
];
const SAMPLE_TOPPINGS = [['Trứng ốp la', 7000], ['Bì', 5000], ['Chả', 8000]];
const SAMPLE_TABLES = 5;

// "Cơm Tấm Cô Ba" → "com-tam-co-ba".
const slugify = (name) => name.toLowerCase().replace(/đ/g, 'd').normalize('NFD').replace(/[\u0300-\u036f]/g, '')
  .replace(/[^a-z0-9]+/g, '-').slice(0, 40).replace(/^-+|-+$/g, '');

const slugTaken = () => new AppError(409, 'SLUG_TAKEN', 'Đường dẫn này đã có quán dùng.');

async function freeSlug(client, name) {
  const base = slugify(name) || 'quan';
  for (let n = 1; ; n += 1) {
    const slug = n === 1 ? base : `${base}-${n}`;
    if (RESERVED.includes(slug)) continue;
    if ((await client.query('SELECT 1 FROM shops WHERE slug = $1', [slug])).rowCount === 0) return slug;
  }
}

async function addSamples(client) {
  for (const [sort, group] of SAMPLE_MENU.entries()) {
    const category = (await client.query('INSERT INTO categories (name, sort_order) VALUES ($1, $2) RETURNING id',
      [group.category, sort + 1])).rows[0].id;
    for (const [i, [name, price]] of group.products.entries()) {
      await client.query(
        'INSERT INTO products (category_id, name, base_price, sort_order, earns_point) VALUES ($1, $2, $3, $4, $5)',
        [category, name, price, i + 1, group.earnsPoint]);
    }
  }
  for (const [i, [name, price]] of SAMPLE_TOPPINGS.entries()) {
    await client.query('INSERT INTO toppings (name, price, sort_order) VALUES ($1, $2, $3)', [name, price, i + 1]);
  }
  await client.query("INSERT INTO pos_tables (name) SELECT 'Bàn ' || n FROM generate_series(1, $1::int) n", [SAMPLE_TABLES]);
}

async function register(userId, input) {
  if (input.slug !== null && RESERVED.includes(input.slug)) throw slugTaken();
  try {
    return await db.systemTransaction(async (client) => {
      // Khóa tài khoản: bấm hai lần không thành hai quán.
      await client.query('SELECT 1 FROM users WHERE id = $1 FOR UPDATE', [userId]);
      // Tạm thời mỗi tài khoản một quán: app chưa có chỗ chọn quán (giai đoạn 4).
      if ((await membershipsOf(userId)).length > 0) {
        throw new AppError(409, 'ALREADY_IN_SHOP', 'Tài khoản này đã thuộc một quán. Dùng email khác để mở quán mới.');
      }
      const slug = input.slug ?? (await freeSlug(client, input.shopName));
      const shop = (await client.query(
        `INSERT INTO shops (name, slug, address, phone, owner_name, plan) VALUES ($1, $2, $3, $4, $5, $6)
         RETURNING id, name, slug, address, phone, plan`,
        [input.shopName, slug, input.address, input.phone, input.ownerName, input.plan])).rows[0];
      // Từ đây các câu INSERT thuộc về quán vừa tạo.
      await client.query("SELECT set_config('app.shop_id', $1, true)", [String(shop.id)]);
      await client.query("INSERT INTO shop_members (user_id, role) VALUES ($1, 'owner')", [userId]);
      await addSamples(client);
      await activityRepo.add(client, userId, 'settings', `Tạo quán ${shop.name}`);
      const { id, ...result } = shop;
      return result;
    });
  } catch (err) {
    if (err.code === '23505' && err.constraint === 'shops_slug_key') throw slugTaken();
    throw err;
  }
}

module.exports = { register, slugify };
