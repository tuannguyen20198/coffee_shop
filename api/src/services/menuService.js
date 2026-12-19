// Ghép thực đơn cho app (việc 7): nhóm → món → tùy chọn theo size / ice / sugar.
const menuRepository = require('../repositories/menuRepository');
const { AppError } = require('../errors');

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

// Hàm thuần: một món cho việc 23 — như món ở việc 7, thêm nhóm và is_available.
function buildProductDetail(product, options) {
  const [category] = buildMenu([product], options).categories;
  return {
    id: product.id,
    category: { id: category.id, name: category.name },
    ...(({ id, ...rest }) => rest)(category.products[0]),
    is_available: !product.is_hidden,
  };
}

const productNotFound = () => new AppError(404, 'PRODUCT_NOT_FOUND', 'Không tìm thấy món này.');

// Việc 23. productId đã là số nguyên dương (route kiểm); không có món → 404.
async function getProduct(productId) {
  const product = await menuRepository.findProductWithCategory(productId);
  if (!product) throw productNotFound();
  const options = await menuRepository.listVisibleOptions([product.id]);
  return buildProductDetail(product, options);
}

// Bỏ dấu, viết thường để "tra", "TRÀ", "trà" đều tìm ra "Trà đào cam sả".
function foldVietnamese(text) {
  return text.normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[đĐ]/g, 'd').toLowerCase();
}

const nameCollator = new Intl.Collator('vi', { sensitivity: 'base', numeric: true });

const SORT_KEYS = {
  price: (a, b) => a.base_price - b.base_price,
  name: (a, b) => nameCollator.compare(a.name, b.name),
};

// Hàm thuần: tìm theo tên rồi sắp xếp món. Nhóm giữ nguyên thứ tự hiển thị của quán,
// chỉ món trong từng nhóm đổi chỗ. sort: 'price' | '-price' | 'name' | '-name' | null (thứ tự của quán).
function filterAndSortProducts(products, { search = null, sort = null } = {}) {
  let result = products;
  if (search) {
    const needle = foldVietnamese(search);
    result = result.filter((p) => foldVietnamese(p.name).includes(needle));
  }
  if (!sort) return result;

  const descending = sort.startsWith('-');
  const compareKey = SORT_KEYS[descending ? sort.slice(1) : sort];
  const categoryRank = new Map();
  for (const p of products) if (!categoryRank.has(p.category_id)) categoryRank.set(p.category_id, categoryRank.size);
  return [...result].sort((a, b) => {
    const byCategory = categoryRank.get(a.category_id) - categoryRank.get(b.category_id);
    if (byCategory !== 0) return byCategory;
    const byKey = compareKey(a, b);
    if (byKey !== 0) return descending ? -byKey : byKey;
    return a.id - b.id; // bằng nhau thì theo mã món để lần nào cũng ra cùng thứ tự
  });
}

// query: kết quả của parseMenuQuery (categoryId, search, sort); không truyền = cả thực đơn như cũ.
async function getMenu({ categoryId = null, search = null, sort = null } = {}) {
  if (categoryId !== null && !(await menuRepository.categoryExists(categoryId))) {
    throw new AppError(404, 'CATEGORY_NOT_FOUND', 'Không có nhóm món này.', { category_id: categoryId });
  }
  const rows = await menuRepository.listVisibleProducts({ categoryId });
  const products = filterAndSortProducts(rows, { search, sort });
  const options = await menuRepository.listVisibleOptions(products.map((p) => p.id));
  return buildMenu(products, options);
}

module.exports = { getMenu, getProduct, productNotFound, buildMenu, buildProductDetail, filterAndSortProducts, foldVietnamese };
