// Màn 2 — Đăng nhập (UC01). Theo docs/dac-ta/man-hinh.md mục 2, hình phác docs/wireframe/dang-nhap.html,
// và docs/api.md mục "Đăng nhập" (việc 1, 2).
// Bước 1: nhập email → "Gửi mã". Bước 2: nhập mã 6 số → "Xác nhận"; "Gửi lại mã"; "Đổi email".
// Lỗi hiện ngay dưới ô nhập, câu tiếng Việt lấy từ server. Lỗi thì giữ nguyên chữ đã nhập.
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api_client.dart';
import '../auth_controller.dart';
import '../widgets.dart';

/// Kiểm định dạng email ở app: server không báo email gõ sai (luôn trả cùng một câu), nên app phải tự chặn.
final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final RegExp _codePattern = RegExp(r'^\d{6}$');

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth});

  static const String title = 'Đăng nhập';

  final AuthController auth;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();

  bool _codeStep = false; // false: bước 1 (email), true: bước 2 (mã)
  String _sentTo = '';
  bool _busy = false;
  String? _emailError;
  String? _codeError;
  String? _generalError; // lỗi không gắn với ô nào (mất mạng...)

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Chạy một việc gọi server: khóa nút trong lúc chờ, lỗi thì trả về để hiện (chữ đã nhập giữ nguyên).
  Future<ApiException?> _run(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _generalError = null;
    });
    try {
      await job();
      return null;
    } on ApiException catch (e) {
      return e;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode({bool resend = false}) async {
    final email = _email.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      setState(() => _emailError = 'Email không đúng định dạng');
      return;
    }
    setState(() => _emailError = null);
    final error = await _run(() => widget.auth.requestCode(email));
    if (!mounted) return;
    if (error == null) {
      setState(() {
        _codeStep = true;
        _sentTo = email;
        _codeError = null;
      });
      if (resend) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Đã gửi lại mã tới $email')));
      }
      return;
    }
    setState(() {
      if (error.isNetwork) {
        _generalError = error.message;
      } else if (_codeStep) {
        // Gửi lại mã bị chặn (quá 5 lần / 15 phút): báo ngay dưới ô mã.
        _codeError = error.fieldErrors['email'] ?? error.message;
      } else {
        _emailError = error.fieldErrors['email'] ?? error.message;
      }
    });
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (!_codePattern.hasMatch(code)) {
      setState(() => _codeError = 'Mã gồm đúng 6 chữ số');
      return;
    }
    setState(() => _codeError = null);
    final error = await _run(() => widget.auth.verifyCode(_sentTo, code));
    // Đúng mã: app tự chuyển sang Trang chủ (main.dart nghe AuthController).
    if (!mounted || error == null) return;
    setState(() {
      if (error.isNetwork) {
        _generalError = error.message;
      } else {
        // OTP_WRONG ("Mã không đúng, bạn còn N lần thử."), OTP_EXPIRED, OTP_TOO_MANY_ATTEMPTS, VALIDATION_FAILED.
        _codeError = error.fieldErrors['code'] ?? error.message;
      }
    });
  }

  void _changeEmail() => setState(() {
    _codeStep = false;
    _code.clear();
    _codeError = null;
    _generalError = null;
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final children = _codeStep
        ? <Widget>[
            Text(
              'Đã gửi mã tới $_sentTo',
              key: const Key('code_sent_to'),
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            AppTextField(
              key: const Key('code_field'),
              label: 'Mã 6 số',
              controller: _code,
              errorText: _codeError,
              keyboardType: TextInputType.number,
              maxLength: 6,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) {
                if (_codeError != null) setState(() => _codeError = null);
              },
              onSubmitted: (_) => _busy ? null : _verify(),
            ),
            const SizedBox(height: 8),
            PrimaryButton(
              key: const Key('verify_button'),
              label: 'Xác nhận',
              loading: _busy,
              onPressed: _verify,
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              children: [
                TextButton(
                  key: const Key('resend_button'),
                  onPressed: _busy ? null : () => _sendCode(resend: true),
                  child: const Text('Gửi lại mã'),
                ),
                TextButton(
                  key: const Key('change_email_button'),
                  onPressed: _busy ? null : _changeEmail,
                  child: const Text('Đổi email'),
                ),
              ],
            ),
          ]
        : <Widget>[
            AppTextField(
              key: const Key('email_field'),
              label: 'Email',
              controller: _email,
              errorText: _emailError,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              onChanged: (_) {
                if (_emailError != null) setState(() => _emailError = null);
              },
              onSubmitted: (_) => _busy ? null : _sendCode(),
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              key: const Key('send_code_button'),
              label: 'Gửi mã',
              loading: _busy,
              onPressed: _sendCode,
            ),
          ];

    return Scaffold(
      appBar: AppBar(title: const Text(LoginScreen.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            ...children,
            if (_generalError != null) ...[
              const SizedBox(height: 12),
              Text(
                _generalError!,
                key: const Key('login_error'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
