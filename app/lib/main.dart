// Màn giới thiệu quán "CàPhê Go" — toàn bộ nằm trong một file.
// Không dùng gói ngoài, không tải ảnh từ mạng: ảnh món là khối màu bo góc.
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'config.dart';
import 'theme.dart';

void main() => runApp(const CaPheGoApp());

/// Một món trong thực đơn. Giá lưu kiểu int (đơn vị đồng).
class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    required this.price,
    required this.color,
  });

  final String id;
  final String name;
  final int price;
  final Color color;
}

/// Danh sách món — một List hằng.
const List<MenuItem> menuItems = [
  MenuItem(
    id: 'ca_phe_sua',
    name: 'Cà phê sữa',
    price: 29000,
    color: Color(0xFF8D6E63),
  ),
  MenuItem(
    id: 'bac_xiu',
    name: 'Bạc xỉu',
    price: 32000,
    color: Color(0xFFD7B899),
  ),
  MenuItem(
    id: 'tra_dao',
    name: 'Trà đào',
    price: 35000,
    color: Color(0xFFFFAB76),
  ),
  MenuItem(
    id: 'banh_mi',
    name: 'Bánh mì',
    price: 27000,
    color: Color(0xFFE0A84E),
  ),
];

/// Số lượng chọn tối đa cho mỗi món.
const int maxQuantity = 99;

/// Định dạng giá: 29000 -> "29.000đ".
String formatPrice(int value) {
  final digits = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  buffer.write('đ');
  return buffer.toString();
}

class CaPheGoApp extends StatelessWidget {
  const CaPheGoApp({super.key, this.clock = DateTime.now, this.httpClient});

  /// "Giờ hiện tại" — test có thể cố định để không phụ thuộc lúc chạy.
  final DateTime Function() clock;

  /// Bộ gọi mạng — test truyền bản giả; để trống thì app tự tạo.
  final http.Client? httpClient;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CàPhê Go',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: IntroScreen(clock: clock, httpClient: httpClient),
    );
  }
}

class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, this.clock = DateTime.now, this.httpClient});

  final DateTime Function() clock;
  final http.Client? httpClient;

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  /// Số lượng đang chọn của từng món (id món -> số lượng).
  final Map<String, int> _quantities = {};

  late final http.Client _client = widget.httpClient ?? http.Client();
  ServerStatus _serverStatus = ServerStatus.checking;
  String _serverReply = '';

  @override
  void initState() {
    super.initState();
    _checkServer();
  }

  @override
  void dispose() {
    // Chỉ đóng bộ gọi mạng do màn hình tự tạo.
    if (widget.httpClient == null) _client.close();
    super.dispose();
  }

  /// Gọi GET /health rồi cập nhật dòng trạng thái ở chân màn.
  Future<void> _checkServer() async {
    if (_serverStatus != ServerStatus.checking) {
      setState(() => _serverStatus = ServerStatus.checking);
    }
    try {
      final reply = await fetchHealthStatus(_client);
      if (!mounted) return;
      setState(() {
        _serverStatus = ServerStatus.ok;
        _serverReply = reply;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _serverStatus = ServerStatus.failed);
    }
  }

  int _quantityOf(MenuItem item) => _quantities[item.id] ?? 0;

  int get _totalQuantity => _quantities.values.fold(0, (sum, q) => sum + q);

  int get _totalPrice =>
      menuItems.fold(0, (sum, item) => sum + item.price * _quantityOf(item));

  void _changeQuantity(MenuItem item, int delta) {
    setState(() {
      _quantities[item.id] = (_quantityOf(item) + delta).clamp(0, maxQuantity);
    });
  }

  /// Mở bảng đặt trước với số lượng đang chọn (chưa chọn thì tính 1 phần).
  /// Đặt thành công thì số lượng món đó về 0.
  Future<void> _preorder(MenuItem item) async {
    final selected = _quantityOf(item);
    final ok = await showPreorderSheet(
      context,
      item,
      quantity: selected == 0 ? 1 : selected,
      clock: widget.clock,
    );
    if (ok && mounted) setState(() => _quantities[item.id] = 0);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_totalQuantity > 0)
            TotalBar(quantity: _totalQuantity, total: _totalPrice),
          ServerStatusBar(
            status: _serverStatus,
            reply: _serverReply,
            onRetry: _checkServer,
          ),
        ],
      ),
      appBar: AppBar(
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'CàPhê Go',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'Đặt trước, lấy liền',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall,
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const InfoBanner(),
          const SizedBox(height: 20),
          Text(
            'Thực đơn',
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          MenuGrid(
            items: menuItems,
            quantityOf: _quantityOf,
            onAdd: (item) => _changeQuantity(item, 1),
            onRemove: (item) => _changeQuantity(item, -1),
            onPreorder: _preorder,
          ),
        ],
      ),
    );
  }
}

/// Banner cam: giờ mở cửa và địa chỉ.
class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Colors.white);

    return Container(
      key: const Key('info_banner'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: brandColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _line(Icons.schedule, 'Mở cửa 7:00 – 22:00 mỗi ngày', style),
          const SizedBox(height: 8),
          _line(
            Icons.place_outlined,
            '123 Nguyễn Huệ, Quận 1, TP. Hồ Chí Minh',
            style,
          ),
        ],
      ),
    );
  }

  // Icon + chữ; chữ dài thì tự xuống dòng thay vì tràn.
  Widget _line(IconData icon, String text, TextStyle? style) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Colors.white, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: style)),
      ],
    );
  }
}

/// Lưới hai cột. Ghép từng cặp món thành một hàng để chiều cao thẻ
/// co giãn theo nội dung (không tràn khi chữ to hoặc màn hẹp 360 px).
class MenuGrid extends StatelessWidget {
  const MenuGrid({
    super.key,
    required this.items,
    required this.quantityOf,
    required this.onAdd,
    required this.onRemove,
    required this.onPreorder,
  });

  final List<MenuItem> items;
  final int Function(MenuItem item) quantityOf;
  final void Function(MenuItem item) onAdd;
  final void Function(MenuItem item) onRemove;
  final void Function(MenuItem item) onPreorder;

  Widget _card(MenuItem item) => MenuCard(
    item: item,
    quantity: quantityOf(item),
    onAdd: () => onAdd(item),
    onRemove: () => onRemove(item),
    onPreorder: () => onPreorder(item),
  );

  static const double spacing = 12;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: spacing));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _card(items[i])),
              const SizedBox(width: spacing),
              Expanded(
                child: i + 1 < items.length
                    ? _card(items[i + 1])
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

/// Thẻ món: khối màu bo góc làm ảnh, tên, giá, chọn số lượng, nút Đặt trước.
class MenuCard extends StatelessWidget {
  const MenuCard({
    super.key,
    required this.item,
    required this.quantity,
    required this.onAdd,
    required this.onRemove,
    required this.onPreorder,
  });

  final MenuItem item;
  final int quantity;
  final VoidCallback onAdd;
  final VoidCallback onRemove;
  final VoidCallback onPreorder;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      key: Key('item_${item.id}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: item.color,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              formatPrice(item.price),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(
                color: brandColor,
                fontWeight: FontWeight.bold,
              ),
            ),
            // Đẩy nút xuống đáy thẻ để nút ở các thẻ cùng hàng thẳng nhau.
            const Spacer(),
            const SizedBox(height: 8),
            QuantitySelector(
              itemId: item.id,
              quantity: quantity,
              onAdd: onAdd,
              onRemove: onRemove,
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: Key('preorder_${item.id}'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: onPreorder,
                child: const Text(
                  'Đặt trước',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hàng "−  số  +" để chọn số lượng; nút tự mờ khi chạm giới hạn 0 hoặc 99.
class QuantitySelector extends StatelessWidget {
  const QuantitySelector({
    super.key,
    required this.itemId,
    required this.quantity,
    required this.onAdd,
    required this.onRemove,
  });

  final String itemId;
  final int quantity;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton.outlined(
          key: Key('remove_$itemId'),
          tooltip: 'Bớt một',
          onPressed: quantity > 0 ? onRemove : null,
          icon: const Icon(Icons.remove),
        ),
        Expanded(
          child: Text(
            '$quantity',
            key: Key('qty_$itemId'),
            textAlign: TextAlign.center,
            maxLines: 1,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        IconButton.filledTonal(
          key: Key('add_$itemId'),
          tooltip: 'Thêm một',
          onPressed: quantity < maxQuantity ? onAdd : null,
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}

/// Dòng tổng ở cuối màn: tổng số món đang chọn và thành tiền.
class TotalBar extends StatelessWidget {
  const TotalBar({super.key, required this.quantity, required this.total});

  final int quantity;
  final int total;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Material(
      key: const Key('total_bar'),
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        bottom: false, // dòng máy chủ bên dưới đã chừa
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Tổng: $quantity món',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                formatPrice(total),
                style: textTheme.titleMedium?.copyWith(
                  color: brandColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Kết nối máy chủ: GET /health
// ---------------------------------------------------------------------------

enum ServerStatus { checking, ok, failed }

/// Gọi GET {apiBaseUrl}/health, trả về `data.status` (vd: "ok").
/// Lỗi mạng, quá [apiTimeout], mã khác 200 hay JSON sai đều ném lỗi.
Future<String> fetchHealthStatus(http.Client client) async {
  final response = await client
      .get(Uri.parse('$apiBaseUrl/health'))
      .timeout(apiTimeout);
  if (response.statusCode != 200) {
    throw http.ClientException('Máy chủ trả mã ${response.statusCode}');
  }
  if (jsonDecode(response.body) case {
    'data': {'status': final String status},
  }) {
    return status;
  }
  throw const FormatException('Thiếu data.status trong phản hồi');
}

/// Dòng trạng thái máy chủ ở chân màn.
class ServerStatusBar extends StatelessWidget {
  const ServerStatusBar({
    super.key,
    required this.status,
    required this.reply,
    required this.onRetry,
  });

  final ServerStatus status;
  final String reply;
  final VoidCallback onRetry;

  static final Color okColor = Colors.green.shade800;
  static final Color errorColor = Colors.red.shade700;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    final Widget content = switch (status) {
      ServerStatus.checking => Text(
        'Đang kết nối máy chủ…',
        key: const Key('server_status'),
        style: textTheme.bodyMedium,
      ),
      ServerStatus.ok => Text(
        'Máy chủ trả về: $reply',
        key: const Key('server_status'),
        style: textTheme.bodyMedium?.copyWith(
          color: okColor,
          fontWeight: FontWeight.w600,
        ),
      ),
      ServerStatus.failed => Row(
        children: [
          Expanded(
            child: Text(
              'Chưa kết nối được máy chủ',
              key: const Key('server_status'),
              style: textTheme.bodyMedium?.copyWith(
                color: errorColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: const Key('server_retry'),
            onPressed: onRetry,
            child: const Text('Thử lại'),
          ),
        ],
      ),
    };

    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: ConstrainedBox(
            // Cao bằng nhau ở mọi trạng thái để màn hình không giật.
            constraints: const BoxConstraints(minHeight: 40),
            child: Align(alignment: Alignment.centerLeft, child: content),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Đặt trước: kiểm tra dữ liệu + bottom sheet
// ---------------------------------------------------------------------------

/// Giờ lấy phải cách hiện tại ít nhất bấy nhiêu phút.
const int minLeadMinutes = 10;

/// Các hàm kiểm tra: trả về null nếu hợp lệ, ngược lại trả về câu báo lỗi.
String? validateName(String value) {
  final words = value.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.length < 2) return 'Nhập họ tên từ hai từ trở lên';
  return null;
}

String? validatePhone(String value) {
  if (!RegExp(r'^0\d{9}$').hasMatch(value.trim())) {
    return 'Số điện thoại phải có đúng 10 số, bắt đầu bằng 0';
  }
  return null;
}

String? validatePickupTime(TimeOfDay? time, DateTime now) {
  if (time == null) return 'Chọn giờ lấy';
  final pickup = DateTime(now.year, now.month, now.day, time.hour, time.minute);
  final earliest = now.add(const Duration(minutes: minLeadMinutes));
  if (pickup.isBefore(earliest)) {
    return 'Giờ lấy phải sau hiện tại ít nhất $minLeadMinutes phút';
  }
  return null;
}

/// 8:05 -> "08:05".
String formatTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Mở bottom sheet đặt trước [quantity] phần [item]; gửi hợp lệ thì hiện
/// SnackBar 3 giây và trả về true. [clock] cho phép test cố định "giờ hiện tại".
Future<bool> showPreorderSheet(
  BuildContext context,
  MenuItem item, {
  int quantity = 1,
  DateTime Function() clock = DateTime.now,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final submitted = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => PreorderSheet(item: item, quantity: quantity, clock: clock),
  );
  if (submitted == true) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Đã ghi nhận đơn đặt trước'),
        duration: Duration(seconds: 3),
      ),
    );
  }
  return submitted == true;
}

class PreorderSheet extends StatefulWidget {
  const PreorderSheet({
    super.key,
    required this.item,
    this.quantity = 1,
    this.clock = DateTime.now,
  });

  final MenuItem item;
  final int quantity;
  final DateTime Function() clock;

  @override
  State<PreorderSheet> createState() => _PreorderSheetState();
}

class _PreorderSheetState extends State<PreorderSheet> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  TimeOfDay? _pickupTime;

  /// Chỉ hiện lỗi sau khi người dùng đã bấm gửi ít nhất một lần.
  bool _showErrors = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  String? get _nameError =>
      _showErrors ? validateName(_nameController.text) : null;
  String? get _phoneError =>
      _showErrors ? validatePhone(_phoneController.text) : null;
  String? get _timeError =>
      _showErrors ? validatePickupTime(_pickupTime, widget.clock()) : null;

  // Sau lần gửi đầu, gõ tới đâu cập nhật lỗi tới đó.
  void _onChanged(String _) {
    if (_showErrors) setState(() {});
  }

  Future<void> _pickTime() async {
    final suggested = TimeOfDay.fromDateTime(
      widget.clock().add(const Duration(minutes: minLeadMinutes + 5)),
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: _pickupTime ?? suggested,
      helpText: 'Chọn giờ lấy',
      cancelText: 'Huỷ',
      confirmText: 'Chọn',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _pickupTime = picked);
  }

  void _submit() {
    final valid =
        validateName(_nameController.text) == null &&
        validatePhone(_phoneController.text) == null &&
        validatePickupTime(_pickupTime, widget.clock()) == null;
    if (valid) {
      Navigator.pop(context, true);
    } else {
      setState(() => _showErrors = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + keyboardHeight),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Đặt trước',
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.item.name} × ${widget.quantity} · '
              '${formatPrice(widget.item.price * widget.quantity)}',
              key: const Key('preorder_item_name'),
              style: textTheme.titleMedium?.copyWith(color: brandColor),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('preorder_name'),
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              onChanged: _onChanged,
              decoration: InputDecoration(
                labelText: 'Họ tên',
                border: const OutlineInputBorder(),
                errorText: _nameError,
                errorMaxLines: 2,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('preorder_phone'),
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              onChanged: _onChanged,
              decoration: InputDecoration(
                labelText: 'Số điện thoại',
                border: const OutlineInputBorder(),
                errorText: _phoneError,
                errorMaxLines: 2,
              ),
            ),
            const SizedBox(height: 12),
            InkWell(
              key: const Key('preorder_time'),
              onTap: _pickTime,
              borderRadius: BorderRadius.circular(4),
              child: InputDecorator(
                isEmpty: _pickupTime == null,
                decoration: InputDecoration(
                  labelText: 'Giờ lấy',
                  border: const OutlineInputBorder(),
                  suffixIcon: const Icon(Icons.schedule),
                  errorText: _timeError,
                  errorMaxLines: 2,
                ),
                child: Text(
                  _pickupTime == null ? '' : formatTime(_pickupTime!),
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('preorder_submit'),
              onPressed: _submit,
              child: const Text('Gửi đơn đặt trước'),
            ),
          ],
        ),
      ),
    );
  }
}
