// Dashboard doanh thu (chủ quán). Số liệu do server tính; tự tải lại mỗi 15 giây.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../models.dart';
import 'date_stepper.dart';
import 'pos_models.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.api});
  final ApiClient api;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _period = 'day';
  DateTime? _anchor; // null = kỳ hiện tại
  Map<String, dynamic>? _report;
  PosMenu? _menu;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final period = _period;
    final anchor = _anchor;
    final date = anchor == null ? '' : '&date=${isoDay(anchor)}';
    try {
      _menu ??= PosMenu(await widget.api.get('/pos/menu'));
      final data = await widget.api.get('/pos/reports/day?period=$period$date');
      // Đổi kỳ hoặc ngày trong lúc chờ: bỏ câu trả lời cũ.
      if (mounted && period == _period && anchor == _anchor) {
        setState(() {
          _report = data;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _show(String period, DateTime? anchor) {
    setState(() {
      _period = period;
      _anchor = anchor;
      _report = null;
      _error = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final r = _report;
    return Scaffold(
      appBar: AppBar(title: const Text('Doanh thu')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final p in periodNames.entries)
                ChoiceChip(
                  key: Key('period_${p.key}'),
                  label: Text(p.value),
                  selected: _period == p.key,
                  onSelected: (_) => _show(p.key, null),
                ),
            ],
          ),
          DateStepper(
            anchor: _anchor,
            period: _period,
            onChanged: (d) => _show(_period, d),
          ),
          if (_error != null) Text(_error!),
          if (r == null && _error == null)
            const Center(child: CircularProgressIndicator()),
          if (r != null) ..._alerts(r['alerts']),
          if (r != null) ..._content(r),
        ],
      ),
    );
  }

  /// Việc cần để ý lúc này (không theo kỳ đang xem).
  List<Widget> _alerts(Map<String, dynamic>? a) {
    if (a == null) return const [];
    final low = a['low_stock'] as List<dynamic>;
    final shift = a['open_shift'] as Map<String, dynamic>?;
    Widget alert(String key, IconData icon, String text) => Card(
      child: ListTile(key: Key(key), leading: Icon(icon), title: Text(text)),
    );
    final opened = '${shift?['opened_at']}';
    return [
      if (low.isNotEmpty)
        alert(
          'alert_stock',
          Icons.inventory_2,
          'Sắp hết: ${[for (final i in low) '${i['name']} (còn ${i['stock']} ${i['unit']})'].join(', ')}',
        ),
      if (a['debtors'] > 0)
        alert(
          'alert_debt',
          Icons.menu_book,
          '${a['debtors']} khách còn nợ ${formatPrice(a['debt_total'])}',
        ),
      if (shift != null)
        alert(
          'alert_shift',
          Icons.point_of_sale,
          'Ca đang mở từ ${opened.substring(11, 16)} ${opened.substring(8, 10)}/${opened.substring(5, 7)}',
        ),
    ];
  }

  List<Widget> _content(Map<String, dynamic> r) {
    final dishes = (r['dishes'] as List).cast<Map<String, dynamic>>();
    final revenue = r['revenue'] as int;
    // Tỷ trọng tính trên tiền món trước giảm giá, để cộng lại đúng 100%.
    final dishTotal = dishes.fold(0, (s, d) => s + (d['revenue'] as int));
    final byRevenue = [...dishes]
      ..sort((a, b) => (b['revenue'] as int).compareTo(a['revenue'] as int));
    // Bán chậm: món đang bán có ít phần nhất, kể cả món chưa bán được phần nào.
    final sold = {for (final d in dishes) d['name']: d['quantity'] as int};
    final slow = [
      for (final p in _menu!.products)
        if (!p.hidden) (p.name, sold[p.name] ?? 0),
    ]..sort((a, b) => a.$2.compareTo(b.$2));

    String? compare;
    if (_period == 'day') {
      final yesterday = r['yesterday_revenue'] as int;
      final before = _anchor == null ? 'hôm qua' : 'hôm trước';
      compare = yesterday == 0
          ? '${_anchor == null ? 'Hôm qua' : 'Hôm trước'} chưa có doanh thu'
          : '${revenue >= yesterday ? '▲' : '▼'} '
                '${((revenue - yesterday).abs() * 100 / yesterday).round()}% so với $before '
                '(${formatPrice(yesterday)})';
    }

    Widget stat(String label, String value) => SizedBox(
      width: 170,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label),
              Text(value, style: Theme.of(context).textTheme.titleLarge),
            ],
          ),
        ),
      ),
    );

    return [
      const SizedBox(height: 8),
      Wrap(
        children: [
          stat('Doanh thu', formatPrice(revenue)),
          stat('Số đơn', '${r['orders']}'),
          stat('Trung bình mỗi đơn', formatPrice(r['average_order'])),
          stat('Tiền mặt', formatPrice(r['cash_revenue'])),
          stat('Chuyển khoản', formatPrice(r['transfer_revenue'])),
          stat('Bán nợ', formatPrice(r['debt_revenue'] ?? 0)),
          stat('Đơn online', formatPrice(r['online_revenue'] ?? 0)),
          stat(
            'Tại quán',
            formatPrice(revenue - ((r['online_revenue'] ?? 0) as int)),
          ),
          stat('Số món đã bán', '${r['items_sold']}'),
          stat('Đã giảm giá', formatPrice(r['discount_total'] ?? 0)),
          stat('Phí giao đã thu', formatPrice(r['delivery_total'] ?? 0)),
          stat('Giờ cao điểm 10:00–12:30', formatPrice(r['peak_revenue'])),
        ],
      ),
      if (compare != null) Text(compare),
      _Bars('Doanh thu theo giờ', [
        for (final h in r['by_hour'])
          ('${h['hour']} giờ', h['revenue'], formatPrice(h['revenue'])),
      ]),
      _Bars(_anchor == null ? '7 ngày gần nhất' : '7 ngày cuối kỳ', [
        for (final d in r['last_7_days'])
          (
            '${d['day']}'.substring(5).split('-').reversed.join('/'),
            d['revenue'],
            formatPrice(d['revenue']),
          ),
      ]),
      _Bars('Top 10 món bán chạy', [
        for (final d in dishes.take(10))
          (d['name'], d['quantity'], '${d['quantity']} phần'),
      ]),
      _Bars('Doanh thu và tỷ trọng từng món', [
        for (final d in byRevenue)
          (
            d['name'],
            d['revenue'],
            '${formatPrice(d['revenue'])} · '
                '${dishTotal == 0 ? 0 : (d['revenue'] * 100 / dishTotal).round()}%',
          ),
      ]),
      _Bars('Món bán chậm', [
        for (final (name, quantity) in slow.take(5))
          (name, quantity, '$quantity phần'),
      ]),
      _Bars('Topping được gọi nhiều', [
        for (final t in r['toppings'])
          (t['name'], t['quantity'], '${t['quantity']} phần'),
      ]),
    ];
  }
}

/// Biểu đồ cột ngang: tên, số để vẽ, chữ hiện bên phải. Đọc được cả trên điện thoại.
class _Bars extends StatelessWidget {
  const _Bars(this.title, this.rows);
  final String title;
  final List<(String, int, String)> rows;

  @override
  Widget build(BuildContext context) {
    final max = rows.fold(1, (m, r) => r.$2 > m ? r.$2 : m);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (rows.isEmpty) const Text('Chưa có số liệu'),
          for (final (label, value, text) in rows) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
                Text(text),
              ],
            ),
            LinearProgressIndicator(value: value / max, minHeight: 10),
          ],
        ],
      ),
    );
  }
}
