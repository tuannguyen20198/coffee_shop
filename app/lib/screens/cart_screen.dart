// Màn 5 — Giỏ hàng. Nội dung theo docs/dac-ta/man-hinh.md, mục 5 (UC04, UC05, UC08).
// Tạm thời chỉ hiện tên màn; bài sau làm nội dung thật.
import 'package:material_ui/material_ui.dart';

import '../widgets.dart';

class CartScreen extends StatelessWidget {
  const CartScreen({super.key});

  static const String title = 'Giỏ hàng';

  @override
  Widget build(BuildContext context) => const ScreenPlaceholder(title: title);
}
