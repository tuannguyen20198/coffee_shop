// Màn 2 — Đăng nhập. Nội dung theo docs/dac-ta/man-hinh.md, mục 2 (UC01).
// Tạm thời chỉ hiện tên màn; bài sau làm nội dung thật.
import 'package:material_ui/material_ui.dart';

import '../widgets.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  static const String title = 'Đăng nhập';

  @override
  Widget build(BuildContext context) => const ScreenPlaceholder(title: title);
}
