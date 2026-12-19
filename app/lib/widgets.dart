// Thành phần dùng chung của app CàPhê Go.
// Màu và cỡ chữ lấy từ theme (lib/theme.dart), không khai ở đây.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'theme.dart';

/// Thẻ món trong lưới thực đơn: ô ảnh, tên món, giá (server trả về, app chỉ hiện).
class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.name,
    required this.price,
    this.imageUrl,
    this.onTap,
  });

  final String name;

  /// Giá size M do server trả về (đồng). App không tự tính.
  final int price;
  final String? imageUrl;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final placeholder = ColoredBox(
      color: AppColors.of(context).imagePlaceholder,
      child: Center(
        child: Icon(
          Icons.local_cafe_outlined,
          color: theme.colorScheme.primary,
        ),
      ),
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Ô ảnh co theo chỗ còn lại, để chữ phóng to (cài đặt cỡ chữ của máy) không làm thẻ tràn.
            Expanded(
              child: imageUrl == null
                  ? placeholder
                  : Image.network(
                      imageUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => placeholder,
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatPrice(price),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nút chính của màn (ví dụ "Gửi mã", "Đặt trước"). Đang chờ server thì khóa nút và hiện vòng xoay,
/// để khách không bấm hai lần.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: loading ? null : onPressed,
      child: loading
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label),
    );
  }
}

/// Ô nhập có nhãn và dòng lỗi đỏ bên dưới.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.label,
    this.controller,
    this.hint,
    this.errorText,
    this.keyboardType,
    this.maxLength,
    this.onChanged,
    this.onSubmitted,
    this.inputFormatters,
    this.autofillHints,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? errorText;
  final TextInputType? keyboardType;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Lọc chữ gõ vào, ví dụ chỉ nhận chữ số cho ô mã 6 số.
  final List<TextInputFormatter>? inputFormatters;

  /// Gợi ý cho máy tự điền (email, mã một lần nhận qua tin nhắn / email).
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLength: maxLength,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      inputFormatters: inputFormatters,
      autofillHints: autofillHints,
      autocorrect: false,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: errorText,
      ),
    );
  }
}

/// Màn trống: chưa có dữ liệu (ví dụ "Chưa có đơn nào"). Có thể kèm một nút.
class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _CenteredMessage(
      icon: Icon(icon, size: 56, color: theme.colorScheme.outline),
      message: message,
      action: actionLabel == null
          ? null
          : OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
    );
  }
}

/// Màn lỗi: không tải được (mất mạng, server lỗi), luôn có nút "Thử lại".
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _CenteredMessage(
      icon: Icon(
        Icons.cloud_off_outlined,
        size: 56,
        color: theme.colorScheme.error,
      ),
      message: message,
      action: FilledButton.tonal(
        key: const Key('error_retry'),
        onPressed: onRetry,
        child: const Text('Thử lại'),
      ),
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({
    required this.icon,
    required this.message,
    this.action,
  });

  final Widget icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

/// Khung tạm cho màn chưa làm: thanh tiêu đề + tên màn ở giữa.
/// Mỗi màn trong lib/screens/ dùng tạm khung này, bài sau thay bằng nội dung thật.
class ScreenPlaceholder extends StatelessWidget {
  const ScreenPlaceholder({super.key, required this.title, this.bottom});

  final String title;

  /// Phần gắn ở chân màn (ví dụ dòng trạng thái máy chủ).
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Text(
          title,
          key: const Key('screen_title'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      bottomNavigationBar: bottom,
    );
  }
}

/// Nút  −  2  +  để tăng / giảm số lượng. Truyền null cho [onAdd] / [onRemove] để khóa nút đó.
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.quantity,
    required this.onAdd,
    required this.onRemove,
  });

  final int quantity;
  final VoidCallback? onAdd;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.outlined(
          key: const Key('qty_minus'),
          tooltip: 'Bớt một',
          onPressed: onRemove,
          icon: const Icon(Icons.remove),
        ),
        SizedBox(
          width: 40,
          child: Text(
            '$quantity',
            key: const Key('qty_value'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton.outlined(
          key: const Key('qty_plus'),
          tooltip: 'Thêm một',
          onPressed: onAdd,
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}
