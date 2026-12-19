// Màn 4 — Chi tiết món. Nội dung theo docs/dac-ta/man-hinh.md, mục 4 (UC04).
// Tạm thời chỉ hiện tên màn; bài sau làm nội dung thật.
import 'package:material_ui/material_ui.dart';

import '../widgets.dart';

class ProductDetailScreen extends StatelessWidget {
  const ProductDetailScreen({super.key});

  static const String title = 'Chi tiết món';

  @override
  Widget build(BuildContext context) => const ScreenPlaceholder(title: title);
}
