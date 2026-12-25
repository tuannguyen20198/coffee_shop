// Chọn ngày / tuần / tháng / năm đang xem, lùi tới bằng hai nút mũi tên.
// Ngày theo giờ Việt Nam; tính trên UTC để không lệch vì giờ mùa hè của máy.
import 'package:material_ui/material_ui.dart';

const periodNames = {
  'day': 'Ngày',
  'week': 'Tuần',
  'month': 'Tháng',
  'year': 'Năm',
};

DateTime todayInVietnam() {
  final now = DateTime.now().toUtc().add(const Duration(hours: 7));
  return DateTime.utc(now.year, now.month, now.day);
}

/// Ngày dạng YYYY-MM-DD để gửi server.
String isoDay(DateTime d) => d.toIso8601String().substring(0, 10);

/// Lùi (step = -1) hoặc tới (step = 1) một kỳ. Trả null nếu đã về kỳ hiện tại,
/// để màn tự theo ngày mới khi qua nửa đêm.
DateTime? shiftPeriod(DateTime? anchor, String period, int step) {
  final today = todayInVietnam();
  final d = anchor ?? today;
  final next = switch (period) {
    'week' => d.add(Duration(days: 7 * step)),
    // Lấy ngày cuối tháng / năm để biểu đồ 7 ngày là 7 ngày cuối kỳ.
    'month' => DateTime.utc(d.year, d.month + step + 1, 0),
    'year' => DateTime.utc(d.year + step, 12, 31),
    _ => d.add(Duration(days: step)),
  };
  return next.isBefore(today) ? next : null;
}

String _short(DateTime d) =>
    '${'${d.day}'.padLeft(2, '0')}/${'${d.month}'.padLeft(2, '0')}';

String periodLabel(DateTime? anchor, String period) {
  final d = anchor ?? todayInVietnam();
  final monday = d.subtract(Duration(days: d.weekday - 1));
  final (current, past) = switch (period) {
    'week' => (
      'Tuần này',
      'Tuần ${_short(monday)} – ${_short(monday.add(const Duration(days: 6)))}/${d.year}',
    ),
    'month' => ('Tháng này', 'Tháng ${d.month}/${d.year}'),
    'year' => ('Năm nay', 'Năm ${d.year}'),
    _ => ('Hôm nay', '${_short(d)}/${d.year}'),
  };
  return anchor == null ? current : past;
}

class DateStepper extends StatelessWidget {
  const DateStepper({
    super.key,
    required this.anchor,
    required this.onChanged,
    this.period = 'day',
  });

  /// null = kỳ hiện tại.
  final DateTime? anchor;
  final String period;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      IconButton(
        key: const Key('date_previous'),
        tooltip: 'Lùi lại',
        onPressed: () => onChanged(shiftPeriod(anchor, period, -1)),
        icon: const Icon(Icons.chevron_left),
      ),
      Flexible(
        child: Text(
          periodLabel(anchor, period),
          key: const Key('date_label'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      IconButton(
        key: const Key('date_next'),
        tooltip: 'Tới',
        onPressed: anchor == null
            ? null
            : () => onChanged(shiftPeriod(anchor, period, 1)),
        icon: const Icon(Icons.chevron_right),
      ),
    ],
  );
}
