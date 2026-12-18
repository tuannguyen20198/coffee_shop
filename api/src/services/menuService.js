// Ghép thực đơn cho app (việc 7): nhóm → món → tùy chọn theo size / ice / sugar.
const menuRepository = require('../repositories/menuRepository');

const OPTION_GROUPS = ['size', 'ice', 'sugar'];

// Hàm thuần: từ các dòng database ra đúng hình dạng docs/api.md. Tách riêng để test không cần database.
function buildMenu(products, options) {
  const optionsByProduct = new Map();
  for (const o of options) {
    if (!optionsByProduct.has(o.product_id)) {
      optionsByProduct.set(o.product_id, Object.fromEntries(OPTION_GROUPS.map((g) => [g, []])));
    }
    optionsByProduct.get(o.product_id)[o.option_group].push({
      id: o.id,
      name: o.name,
      price_delta: o.price_delta,
      is_default: o.is_default,
    });
  }

  const categories = [];
  const byCategory = new Map();
  for (const p of products) {
    let category = byCategory.get(p.category_id);
    if (!category) {
      category = { id: p.category_id, name: p.category_name, products: [] };
      byCategory.set(p.category_id, category);
      categories.push(category);
    }
    category.products.push({
      id: p.id,
      name: p.name,
      description: p.description,
      image_url: p.image_url,
      price: p.base_price, // giá gốc = giá size M (docs/erd.md)
      options: optionsByProduct.get(p.id) || { size: [], ice: [], sugar: [] },
    });
  }
  return { categories };
}

async function getMenu() {
  const products = await menuRepository.listVisibleProducts();
  const options = await menuRepository.listVisibleOptions(products.map((p) => p.id));
  return buildMenu(products, options);
}

module.exports = { getMenu, buildMenu };
