# Tiến độ dự án coffee_shop (CàPhê Go)

> Cập nhật file này **sau mỗi bước**. Đây là nguồn sự thật duy nhất về việc đã làm / đang làm / sắp làm.

## Trạng thái hiện tại

- **Đang ở:** Bước 1, 3, 4, 5 đã xong; đã gộp toàn bộ dự án gốc vào `app/` (theo yêu cầu người dùng).
- **Bước tiếp theo:** Bước 2 — sửa cảnh báo `flutter analyze` (xem bên dưới).
- **Đang làm dở:** không có.

## Ứng dụng hiện có

App **CàPhê Go** (`lib/main.dart`, mở khi chạy app):
- AppBar "CàPhê Go" / "Đặt trước, lấy liền"; banner cam `#C2410C` (giờ mở cửa 7:00 – 22:00, địa chỉ tạm).
- Lưới 2 cột 4 món (Cà phê sữa 29k, Bạc xỉu 32k, Trà đào 35k, Bánh mì 27k), ảnh là khối màu bo góc.
- Hàng **− số +** trên mỗi thẻ để chọn số lượng (0–99); dòng **tổng** ở cuối màn khi đã chọn món.
- Nút **Đặt trước** trên mỗi thẻ → bottom sheet (món × số lượng · thành tiền, họ tên, SĐT, giờ lấy); có kiểm tra, báo lỗi đỏ dưới ô, gửi đúng hiện SnackBar 3 giây và đưa số lượng món đó về 0.
- **Test**: 11 test — đều pass.

Code cũ của app **Nhà Cà Phê** vẫn còn trong `lib/` (`screens/menu_screen.dart`, `screens/cart_screen.dart`, `models.dart`, `menu_data.dart`, `widgets.dart`: menu 9 món, lọc danh mục, giỏ hàng, phí giao 15.000đ) nhưng **chưa được `main.dart` mở** và chưa có test.

Chi tiết từng việc đã làm và lý do: xem [NHAT_KY_2026-12-07.md](NHAT_KY_2026-12-07.md).

## Kế hoạch (làm lần lượt, không nhảy bước)

- [x] **Bước 1** — App MVP: menu + giỏ hàng, chạy trên máy ảo iOS & Android, đưa lên Git, viết CLAUDE.md + PROGRESS.md.
- [ ] **Bước 2** — Sửa cảnh báo (nay còn 3: `cart_screen.dart`, `menu_screen.dart`, `widgets.dart`) `flutter analyze`: `package:flutter/material.dart` đã bị deprecated, chuyển sang `package:material_ui/material_ui.dart` (đã có trong pubspec). Kiểm tra lại test + chạy app.
- [x] **Bước 3** — Dự án riêng `app/` (package `caphe_go`): màn giới thiệu quán "CàPhê Go" gói trong một file `app/lib/main.dart` (AppBar 2 dòng, banner #C2410C giờ mở cửa + địa chỉ, lưới 2 cột 4 món với ảnh là khối màu bo góc, List hằng `menuItems`), không gói ngoài, không ảnh mạng, xem tốt ở 360 px.
- [x] **Bước 4** — Nút "Đặt trước" trên mỗi thẻ món → bottom sheet (tên món, họ tên, số điện thoại, giờ lấy); kiểm tra: họ tên ≥ 2 từ, SĐT đúng 10 số bắt đầu bằng 0, giờ lấy ≥ hiện tại + 10 phút; sai hiện errorText đỏ dưới ô, đúng đóng sheet + SnackBar 3 giây. Tất cả trong `lib/main.dart`.
- [x] **Bước 5** — Nút − / + chọn số lượng trên mỗi thẻ (0–99, nút mờ khi chạm giới hạn); bảng Đặt trước mang theo số lượng + thành tiền (chưa chọn thì tính 1 phần), đặt xong số về 0; dòng tổng "Tổng: N món · tiền" ở cuối màn khi có món.
- [x] **Bước 6** — Khung thư mục ở gốc repo: `api/` (src, db/migrations, db/seeds, tests), `docs/` (dac-ta, adr, ban-giao), `.claude/` (commands, skills, agents) — mỗi thư mục có `.gitkeep`; `README.md` gốc (1 dòng/thư mục); `.gitignore` gốc chặn bí mật + file build. _Chưa commit (người dùng xem trước)._
- [ ] **Bước 7** — `.claude/settings.json` (quyền cho Claude: tự chạy / phải hỏi / chặn đọc).
- [ ] **Bước 8** — App: `theme.dart`, `config.dart`, gọi GET /health hiện ở chân màn; Server `api/` Node + Express (cần trình kế hoạch trước).
- [ ] **Bước 9** — Chạy `npm run dev` trong terminal riêng, chỉnh `apiBaseUrl` theo thiết bị.
- [ ] **Bước 10** — _(chờ người dùng quyết định: ví dụ màn hình chi tiết món, chọn size/đá/đường, đặt hàng/thanh toán, lưu giỏ hàng, ...)_

## Vấn đề đang mở

- `flutter analyze`: 3 info `deprecated_member_use` (import `material.dart`) — sẽ xử lý ở Bước 2.
- Sau khi gộp, `lib/main.dart` và test cũ của app Nhà Cà Phê bị thay bằng bản CàPhê Go (quy tắc: trùng thì giữ bản trong `app/`). Màn Menu/Giỏ hàng vẫn còn nhưng chưa được mở từ `main.dart` và chưa có test — bản cũ xem ở commit `6023d57`.
- `android/.../kotlin/com/example/coffee_shop/MainActivity.kt` (từ dự án gốc) thừa, không được dùng (app dùng `com.caphego.caphe_go`).
- `macos/`, `web/` lấy từ dự án gốc, cấu hình vẫn mang tên `coffee_shop`.
- README.md vẫn là mẫu mặc định của Flutter.
- Đơn đặt trước chưa được lưu hay gửi đi đâu (chỉ hiện SnackBar). Số lượng đang chọn mất khi tắt app. Dòng tổng chỉ để xem, chưa có nút đặt cả giỏ. Ô giờ lấy chưa chặn ngoài giờ mở cửa (7:00–22:00). Hộp chọn giờ hiển thị tiếng Anh một phần (chưa bật flutter_localizations).
- Máy ảo Android bị yêu cầu tắt khoảng 30 giây sau khi bật (2026-12-07), chưa rõ nguyên nhân; iPhone 17 không có cửa sổ vì Xcode 27.2 không còn Simulator.app (có DeviceHub.app).

## Nhật ký

| Ngày | Việc đã làm | Kết quả kiểm tra |
|---|---|---|
| 2026-11-27 | Kiểm tra máy ảo: có Android `Medium_Phone_API_37.0` và iOS (iPhone 17, 18 Pro, iPad…) | — |
| 2026-11-27 | Chạy app trên iPhone 17 (iOS 27.2) | Build Xcode OK, app chạy |
| 2026-11-27 | Chạy app trên Android `emulator-5554` (Flutter tự cài Android SDK Platform 36) | Build Gradle OK (~3 phút lần đầu), app chạy |
| 2026-12-07 | `git init`, viết CLAUDE.md (quy tắc) + docs/PROGRESS.md (tiến độ), commit & push lên GitHub | `flutter test`: 2/2 pass; `flutter analyze`: 5 info, 0 error |
| 2026-12-07 | Bước 3: `flutter create app` (dùng sẵn `material_ui` của mẫu), viết màn giới thiệu CàPhê Go trong `app/lib/main.dart` + 3 test (formatPrice, hiển thị đủ & không tràn ở 360 px với chữ x1.0 và x1.3) | `app/`: `flutter analyze` 0 issue; `flutter test` 3/3 pass; chạy trên iPhone 17 OK |
| 2026-12-07 | Gộp dự án gốc vào `app/`: file trùng giữ bản `app/` (main.dart, test, pubspec, android/ios...), file chưa có thì chuyển vào (lib/screens, models, menu_data, widgets, docs, CLAUDE.md, macos, web); xoá file sinh tự động ở gốc | `flutter analyze`: 3 info, 0 error; `flutter test` 3/3 pass |
| 2026-12-07 | Bước 4: nút Đặt trước + bottom sheet kiểm tra họ tên/SĐT/giờ lấy, SnackBar 3 giây; thêm 5 test | `flutter analyze`: 3 info cũ (Bước 2), 0 error/warning mới; `flutter test` 8/8 pass; chạy trên iPhone 17 OK (thẻ có nút) |
| 2026-12-07 | Bước 5: nút − / + chọn số lượng (0–99), nối số lượng vào bảng Đặt trước (đặt xong về 0), dòng tổng cuối màn; thêm 3 test | `flutter analyze`: 3 info cũ (Bước 2), 0 lỗi/cảnh báo mới; `flutter test` 11/11 pass; chạy trên iPhone 17 OK (thẻ có hàng − 0 +) |
| 2026-12-07 | Bước 6: tạo khung thư mục api/, docs/, .claude/ (có .gitkeep), README.md và .gitignore ở gốc | Thử `git check-ignore`: chặn đúng .claude/settings.local.json, api/.env, .env, *.jks, key.properties, build/, .dart_tool/, node_modules/; không chặn api/.env.example, README.md. Chưa commit |
