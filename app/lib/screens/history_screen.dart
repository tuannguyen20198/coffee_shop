// Màn 8 — Lịch sử. Nội dung theo docs/dac-ta/man-hinh.md, mục 8 (UC08, UC07).
// Tạm thời chỉ hiện tên màn; bài sau làm nội dung thật.
import 'package:material_ui/material_ui.dart';

import '../widgets.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  static const String title = 'Lịch sử';

  @override
  Widget build(BuildContext context) => const ScreenPlaceholder(title: title);
}
