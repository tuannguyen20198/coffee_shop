import 'models.dart';

const categories = ['Tất cả', 'Cà phê', 'Trà', 'Bánh'];

const menu = <Product>[
  Product(
    id: 'cf-sua-da',
    name: 'Cà phê sữa đá',
    description: 'Phin truyền thống, sữa đặc béo ngậy',
    price: 29000,
    emoji: '☕',
    category: 'Cà phê',
  ),
  Product(
    id: 'cf-den',
    name: 'Cà phê đen',
    description: 'Robusta rang mộc, đậm vị',
    price: 25000,
    emoji: '☕',
    category: 'Cà phê',
  ),
  Product(
    id: 'bac-xiu',
    name: 'Bạc xỉu',
    description: 'Nhiều sữa, ít cà phê, ngọt dịu',
    price: 32000,
    emoji: '🥛',
    category: 'Cà phê',
  ),
  Product(
    id: 'cf-muoi',
    name: 'Cà phê muối',
    description: 'Lớp kem muối mằn mặn, thơm béo',
    price: 35000,
    emoji: '🧂',
    category: 'Cà phê',
  ),
  Product(
    id: 'latte',
    name: 'Latte',
    description: 'Espresso và sữa tươi đánh mịn',
    price: 45000,
    emoji: '🍮',
    category: 'Cà phê',
  ),
  Product(
    id: 'tra-dao',
    name: 'Trà đào cam sả',
    description: 'Đào miếng giòn, thơm mát',
    price: 39000,
    emoji: '🍑',
    category: 'Trà',
  ),
  Product(
    id: 'matcha',
    name: 'Matcha latte',
    description: 'Matcha Nhật, sữa tươi thanh nhẹ',
    price: 42000,
    emoji: '🍵',
    category: 'Trà',
  ),
  Product(
    id: 'croissant',
    name: 'Bánh sừng bò',
    description: 'Bơ Pháp, nướng giòn mỗi sáng',
    price: 28000,
    emoji: '🥐',
    category: 'Bánh',
  ),
  Product(
    id: 'tiramisu',
    name: 'Tiramisu',
    description: 'Mascarpone mềm mịn, thấm cà phê',
    price: 45000,
    emoji: '🍰',
    category: 'Bánh',
  ),
];
