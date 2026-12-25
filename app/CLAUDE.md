# CLAUDE.md — Quy tắc làm việc cho dự án coffee_shop

File này được Claude đọc tự động mỗi phiên. Mọi người (và Claude) làm theo đúng thứ tự dưới đây.

## 0. Bắt đầu mỗi phiên (BẮT BUỘC, không bỏ qua)

1. Đọc [docs/PROGRESS.md](docs/PROGRESS.md) — biết đã làm gì, đang ở bước nào, bước kế tiếp là gì.
2. Chạy `git status` và `git log --oneline -5` — xem có thay đổi dở dang không.
3. Báo lại cho người dùng 1–2 dòng: "Đang ở bước X, bước tiếp theo là Y" trước khi làm.

## 1. Nguyên tắc làm từng bước (không nhảy bước)

- Chỉ làm **một bước** trong mục "Kế hoạch" của PROGRESS.md tại một thời điểm, theo đúng thứ tự.
- Muốn thêm/đổi/bỏ bước → hỏi người dùng trước, rồi sửa kế hoạch trong PROGRESS.md.
- Mỗi bước phải đi qua đủ vòng: **Làm → Kiểm tra → Ghi chú → Commit**.
  1. **Làm**: sửa code nhỏ gọn, chỉ trong phạm vi bước đó.
  2. **Kiểm tra**: `flutter analyze` (không có error/warning mới) và `flutter test` (tất cả pass). Bước có UI thì chạy app trên máy ảo để xem.
  3. **Ghi chú**: đánh dấu `[x]` bước đó trong PROGRESS.md, thêm 1 dòng vào "Nhật ký" (ngày, việc đã làm, kết quả kiểm tra).
  4. **Commit**: 1 commit cho 1 bước, rồi `git push`.
- Nếu kiểm tra thất bại → không đánh dấu xong, ghi lỗi vào mục "Vấn đề đang mở" của PROGRESS.md.
- Hết phiên mà bước chưa xong → ghi rõ "đang làm dở ở đâu" trong PROGRESS.md rồi mới dừng.

## 2. Quy ước code

- Ngôn ngữ giao diện và comment: **tiếng Việt**. Tên biến/hàm/class: tiếng Anh.
- Giá tiền lưu kiểu `int` (đơn vị đồng, server trả về), hiển thị bằng `formatPrice()` trong `lib/models.dart` → `29.000 đ`. App không tự tính tiền.
- Màu và cỡ chữ chỉ khai trong `lib/theme.dart` (`brandColor`, `AppFontSizes`, `AppColors`, sáng + tối); chỗ khác lấy qua `Theme.of(context)` / `AppColors.of(context)`.
- Chưa dùng thư viện state management ngoài. Muốn thêm thư viện (provider, riverpod, ...) → hỏi trước.
- Widget dùng chung đặt ở `lib/widgets.dart`; mỗi màn hình một file trong `lib/screens/`.
- Nút/phần tử quan trọng có `Key` để test (vd `Key('add_<productId>')`, `Key('cart_bar')`).
- Mỗi tính năng mới phải có ít nhất 1 test trong `test/`.

## 3. Cấu trúc dự án

Dự án Flutter nằm trong `app/` (mọi lệnh `flutter ...` chạy trong `app/`). Server Node + Express nằm trong `api/` ở gốc repo (mọi lệnh `npm ...` chạy trong `api/`). Gốc repo còn có `docs/` (dac-ta, adr, ban-giao), `.claude/settings.json` (quyền cho Claude — giải thích ở `docs/adr/0001-quyen-cho-claude-code.md`), `README.md`, `.gitignore`.

```
app/
  pubspec.yaml         # package caphe_go
  lib/
    main.dart          # CaPheGoApp (theme sáng/tối theo máy): chưa đăng nhập → LoginScreen, đã đăng nhập → MainShell 4 tab
    theme.dart         # brandColor #C2410C, AppFontSizes, AppColors, buildAppTheme(Brightness) — màu và cỡ chữ chỉ ở đây
    config.dart        # apiBaseUrl đọc API_BASE_URL lúc build (--dart-define-from-file=env/dev.json | prod.json; không truyền: localhost, chỉ bản chạy thử), apiBaseUrlProblem, apiTimeout
    session.dart       # Session (vé ngắn, vé dài, người dùng) + SecureSessionStore (Keychain/Keystore, gói flutter_secure_storage)
    api_client.dart    # ApiClient: mọi lần gọi server đi qua đây — kèm Bearer, tự đổi vé (một lần một lúc), ApiException tiếng Việt; getWithMeta / sendFull trả cả `meta` (chia trang)
    auth_controller.dart # AuthController (ChangeNotifier): mở app đọc phiên, xin mã, nhập mã, đăng xuất, xóa tài khoản (việc 6), phiên hết → về Đăng nhập
    menu.dart          # MenuProduct/MenuOption/MenuCategory, fetchMenu (việc 7), fetchProduct (việc 23), previewPrice (chỉ để xem)
    cart.dart          # CartController (giỏ trên máy: món, size, đá, đường, số lượng 1–20), fetchQuote (việc 8: tiền + mã giảm giá do server tính)
    order.dart         # Đặt đơn việc 9 (placeOrder, RequestIdKeeper: bấm lại cùng request_id), giờ lấy giờ VN (pickupError, pickupIso), giờ mở cửa việc 21 (mặc định 6:30–21:00), noteError ≤ 200; OrderDetail + fetchOrder / cancelOrder (việc 11, 12)
    history.dart       # Lịch sử việc 10 (OrderSummary, fetchOrderHistory có chia trang), Đặt lại UC08 (planReorder: so món cũ việc 11 với thực đơn việc 7)
    order_live.dart    # Kênh WebSocket báo trạng thái một đơn (OrderLiveChannel): nối bằng vé ngắn, nối lại chờ 1–30 giây, 4401/401 → đổi vé, 403/404 hoặc đơn xong → thôi
    live_socket.dart   # LiveSocket / LiveConnector; bản thật live_socket_io.dart (dart:io, không thêm gói), web live_socket_stub.dart (không có kênh). ApiClient.liveConnector null = không mở kênh (test)
    push_tokens.dart   # Thông báo đẩy: PushTokenSource, PushRegistrar — khách đăng nhập → xin quyền (Android 13+) → đăng ký mã (việc 25), Đăng xuất → xóa mã trước (việc 26); nhân viên bỏ qua; orderCodeFromPushData; PushHintStore (nhắc 'tắt thông báo' một lần)
    push_firebase.dart # Bản thật PushTokenSource (firebase_core + firebase_messaging, Android + iOS; iPhone thật cần khóa APNs, chưa có); web / máy tính: null. app đang mở: tự hiện bằng flutter_local_notifications (kênh order_ready). main.dart: bấm thông báo (đang mở / chạy nền / app đóng) → mở Theo dõi đơn
    shop_orders.dart   # Đơn của quán (nhân viên, chủ quán): ShopOrder, fetchShopOrders (việc 24), advanceShopOrder (việc 22 / 14), canSeeShopOrders
    models.dart        # formatPrice(): 29000 → "29.000 đ"
    widgets.dart       # ProductCard, PrimaryButton, AppTextField, EmptyView, ErrorView, QuantityStepper, ScreenPlaceholder
    screens/           # 12 màn theo docs/dac-ta/man-hinh.md, mỗi màn một file (tạm chỉ hiện tên màn)
      welcome_screen.dart login_screen.dart home_screen.dart product_detail_screen.dart cart_screen.dart
      checkout_screen.dart order_tracking_screen.dart history_screen.dart points_screen.dart
      notifications_screen.dart profile_screen.dart shop_admin_screen.dart
      # home_screen.dart: lưới món GET /menu (4 trạng thái). product_detail_screen.dart: GET /menu/products/{id}, size/đá/đường, món tạm hết.
      # cart_screen.dart: mở từ nút giỏ ở Trang chủ; giá/giảm/tổng từ việc 8, ô mã giảm giá, nút Thanh toán → checkout_screen.dart.
      # checkout_screen.dart: giờ lấy, tiền mặt / VietQR, ghi chú; Xác nhận gọi việc 9, khóa nút khi chờ; xong xóa giỏ, hiện mã đơn, "Xem đơn" → order_tracking_screen.dart.
      # history_screen.dart: tab Lịch sử, tải khi mở tab, cuộn tải trang sau, chạm đơn → Theo dõi đơn, Đặt lại → Giỏ hàng.
      # order_tracking_screen.dart: việc 11 (trạng thái, món, tiền, đếm ngược VietQR, lý do hủy), tự cập nhật qua kênh WebSocket (tin đổi trạng thái → tải lại việc 11) + Tải lại bằng tay, Hủy đơn việc 12 khi chưa pha.
      # shop_orders_screen.dart: tab thứ 5 "Đơn quán" chỉ cho nhân viên / chủ quán; danh sách việc 24, nút Bắt đầu pha → Xong → Đã giao, đơn VietQR chưa trả khóa nút.
      # login_screen.dart: 2 bước email → mã 6 số (thật). profile_screen.dart: email + Đăng xuất + Xóa tài khoản (chỉ khách); tạm có danh sách màn phụ, chỉ ở bản chạy thử (!kReleaseMode)
  env/                 # dev.json (máy ảo Android 10.0.2.2), prod.json (trống, điền ở bài 7.4) — chỉ địa chỉ công khai, KHÔNG để bí mật
  test/                # format, theme, widgets, app_shell, api_client, login, menu, cart, checkout, order_tracking, history, delete_account; helpers.dart (FakeAuthServer: máy chủ giả việc 1–4, 6–12, 23; sampleOrder, orderItem)
  docs/PROGRESS.md       # Tiến độ, kế hoạch, nhật ký — CẬP NHẬT SAU MỖI BƯỚC
  docs/NHAT_KY_*.md      # Nhật ký chi tiết từng phiên (lý do, cách kiểm tra, việc còn ngỏ)
```

## 4. Lệnh thường dùng

```bash
cd app                                              # chạy mọi lệnh bên dưới trong app/
flutter pub get
flutter analyze
flutter test
flutter emulators                                   # liệt kê máy ảo
flutter emulators --launch Medium_Phone_API_37.0    # bật máy ảo Android
flutter emulators --launch apple_ios_simulator      # bật máy ảo iOS
flutter run -d emulator-5554 --dart-define-from-file=env/dev.json   # Android (máy ảo) — phải thêm file env
flutter run -d "iPhone 17 Pro"                     # máy ảo iOS — địa chỉ mặc định, không cần cờ
cd ../api && npm run dev                            # bật server (cổng 3000)
npm test                                            # test server
```

## 5. Môi trường (máy của người dùng)

- Flutter 3.50.1 (stable), Dart SDK ^3.14.0, macOS (Apple Silicon).
- Máy ảo Android: `Medium_Phone_API_37.0` (id thiết bị khi chạy: `emulator-5554`).
- Máy ảo iOS: iPhone 17 (iOS 27.2) và nhiều máy khác (`xcrun simctl list devices`).
- `adb` không nằm trong PATH; đường dẫn đầy đủ: `~/Library/Android/sdk/platform-tools/adb`.
- Xcode 27.2 **không còn Simulator.app** (lệnh `open -a Simulator` báo không tìm thấy) → máy ảo iOS chạy ngầm, không có cửa sổ. Thử `open /Applications/Xcode.app/Contents/Applications/DeviceHub.app` (chưa xác nhận hiện được máy ảo). Chụp màn hình máy ảo iOS: `xcrun simctl io booted screenshot <file>.png`.
- Máy ảo Android: bật bằng `nohup ~/Library/Android/sdk/emulator/emulator -avd Medium_Phone_API_37.0 &` (07/12/2026 máy ảo bị tắt sau ~30 giây, chưa rõ nguyên nhân).

## 6. Git

- Nhánh chính: `main`. Remote: GitHub (SSH, tài khoản `tuannguyen20198`).
- Commit message tiếng Việt, ngắn gọn, bắt đầu bằng loại: `feat:`, `fix:`, `docs:`, `test:`, `refactor:`, `chore:`.
- Không commit `build/`, `.dart_tool/`, file bí mật (`.env`, keystore, `key.properties`).
