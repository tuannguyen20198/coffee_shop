// Màn 1 — Màn chào. Nội dung theo docs/dac-ta/man-hinh.md, mục 1 (dẫn tới UC01, UC03).
// Tạm thời chỉ hiện tên màn; bài sau làm nội dung thật.
import 'package:material_ui/material_ui.dart';

import '../widgets.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  static const String title = 'Màn chào';

  @override
  Widget build(BuildContext context) => const ScreenPlaceholder(title: title);
}
