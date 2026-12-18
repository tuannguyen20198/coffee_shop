# Tiến độ dự án coffee_shop (CàPhê Go)

> Cập nhật file này **sau mỗi bước**. Đây là nguồn sự thật duy nhất về việc đã làm / đang làm / sắp làm.

## Trạng thái hiện tại

- **Đang ở:** Bước 1–18 đã xong (Bước 10: tài liệu thiết kế + chốt công nghệ; Bước 11: sơ đồ dữ liệu; Bước 12: PostgreSQL bằng Docker Compose; Bước 13: 12 bảng + dữ liệu mẫu; Bước 14: 4 câu SELECT hỏi dữ liệu; Bước 15: migration 002 thêm `orders.note`; Bước 16: tạo đơn trong một giao dịch; Bước 17: lệnh `/kiem-truy-van`; Bước 18: tài liệu API + ADR 0003 đăng nhập).
- **Bước tiếp theo:** Bước 19 — chờ người dùng chọn tính năng (đọc [docs/use-case.md](../../docs/use-case.md), [docs/api.md](../../docs/api.md) và [docs/erd.md](../../docs/erd.md) trước).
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
- [x] **Bước 2** — Sửa 3 cảnh báo `flutter analyze` (`cart_screen.dart`, `menu_screen.dart`, `widgets.dart`): đổi import `package:flutter/material.dart` (deprecated) sang `package:material_ui/material_ui.dart`. Code: commit `ceebff1`.
- [x] **Bước 3** — Dự án riêng `app/` (package `caphe_go`): màn giới thiệu quán "CàPhê Go" gói trong một file `app/lib/main.dart` (AppBar 2 dòng, banner #C2410C giờ mở cửa + địa chỉ, lưới 2 cột 4 món với ảnh là khối màu bo góc, List hằng `menuItems`), không gói ngoài, không ảnh mạng, xem tốt ở 360 px.
- [x] **Bước 4** — Nút "Đặt trước" trên mỗi thẻ món → bottom sheet (tên món, họ tên, số điện thoại, giờ lấy); kiểm tra: họ tên ≥ 2 từ, SĐT đúng 10 số bắt đầu bằng 0, giờ lấy ≥ hiện tại + 10 phút; sai hiện errorText đỏ dưới ô, đúng đóng sheet + SnackBar 3 giây. Tất cả trong `lib/main.dart`.
- [x] **Bước 5** — Nút − / + chọn số lượng trên mỗi thẻ (0–99, nút mờ khi chạm giới hạn); bảng Đặt trước mang theo số lượng + thành tiền (chưa chọn thì tính 1 phần), đặt xong số về 0; dòng tổng "Tổng: N món · tiền" ở cuối màn khi có món.
- [x] **Bước 6** — Khung thư mục ở gốc repo: `api/` (src, db/migrations, db/seeds, tests), `docs/` (dac-ta, adr, ban-giao), `.claude/` (commands, skills, agents) — mỗi thư mục có `.gitkeep`; `README.md` gốc (1 dòng/thư mục); `.gitignore` gốc chặn bí mật + file build. Commit `83061e8`.
- [x] **Bước 7** — `.claude/settings.json` (16 tự chạy / 14 phải hỏi / 4 chặn đọc) + giải thích từng dòng ở `docs/adr/0001-quyen-cho-claude-code.md`.
- [x] **Bước 8** — App: `lib/theme.dart` (màu chủ #C2410C), `lib/config.dart` (`apiBaseUrl` mặc định `http://10.0.2.2:3000/api/v1`), gói `http`, gọi GET /health khi mở app → chân màn xanh "Máy chủ trả về: ok" / đỏ "Chưa kết nối được máy chủ" + Thử lại; Android debug cho phép http. Server `api/`: Express `src/server.js`, cổng 3000 (PORT), `npm run dev`, `.env.example`, 2 test.
- [x] **Bước 9** — `npm run dev` chạy trong cửa sổ Terminal riêng (đang mở). Thiết bị chưa được người dùng ghi rõ → giữ mặc định máy ảo Android.
- [x] **Bước 10** — Tài liệu thiết kế: `docs/use-case.md` + `docs/use-case.puml` (14 use case), `docs/dac-ta/man-hinh.md`, `docs/kien-truc.md` (các khối, 3 dịch vụ ngoài, sơ đồ ký tự), `docs/adr/0002-chon-cong-nghe.md` (Flutter + Node.js 22/Express + PostgreSQL 16 + Docker Compose; vì sao không Supabase/Firebase); CLAUDE.md thêm 2 dòng chỉ đường, ghi PostgreSQL 16.
- [x] **Bước 11** — Sơ đồ dữ liệu `docs/erd.md` (chưa có SQL): đúng 12 bảng (users, otp_codes, refresh_tokens, categories, products, product_options, orders, order_items, vouchers, point_history, devices, notifications), khóa chính/khóa ngoại, một–nhiều/nhiều–nhiều, sơ đồ Mermaid; giá và tùy chọn chép lại lúc bán; bảng dữ liệu nằm ở điện thoại hay server; 5 thứ app không được tự tính.
- [x] **Bước 12** — `docker-compose.yml` ở gốc: PostgreSQL 16.4 (container `caphego-db`, ổ chứa có tên `caphego-db-data`, healthcheck `pg_isready`) + Adminer 5.3.0 (http://localhost:8080), cả hai chỉ mở ở 127.0.0.1; tên đăng nhập/mật khẩu/database `caphego` trong `.env` ở gốc (chép từ `.env.example`, mật khẩu thử ngẫu nhiên, Git chặn).
- [x] **Bước 13** — `api/db/schema.sql`: 12 bảng theo `docs/erd.md` kèm luật chặn (khóa ngoại, check số lượng ≥ 1, trạng thái trong 5 giá trị placed/preparing/ready/picked_up/cancelled, tổng = tạm tính − giảm…), đã nạp vào `caphego-db`. `api/db/seeds/001_du_lieu_mau.sql`: xóa sạch rồi nạp lại — 4 nhóm, 20 món (1 tên dài, 1 hết hàng), 120 tùy chọn, 1 chủ quán, 1 nhân viên, Lan 5 đơn đủ 5 trạng thái, Bảo 0 đơn, 3 voucher (GIAM20K dùng được, HETHAN10 hết hạn, HETLUOT hết lượt). README ghi lệnh nạp.
- [x] **Bước 14** — `docs/du-lieu/cau-hoi.sql`: 4 câu SELECT, mỗi câu 1 dòng chú thích — doanh thu hôm nay theo nhóm món (giờ Asia/Ho_Chi_Minh, bỏ đơn hủy, tiền món trước voucher/điểm), 5 món bán chạy 7 ngày qua (từ 5 ly), đơn `placed` chờ quá 10 phút (schema không có `pending`), khách chưa đặt đơn nào.
- [x] **Bước 15** — `api/db/migrations/002_them_ghi_chu_don.up.sql` / `.down.sql`: thêm cột `orders.note` (ghi chú của khách) cho phép rỗng, app cũ không gửi note vẫn tạo được đơn; đầu file up ghi 2 bước để dành (003 điền `''` cho dòng cũ, 004 `SET DEFAULT ''` + `NOT NULL`). Không sửa `schema.sql`.
- [x] **Bước 16** — `docs/du-lieu/tao-don.sql`: tạo 1 đơn cho Lan (2 dòng món, voucher GIAM20K, cộng điểm) trong một khối BEGIN … COMMIT; biến psql `-v ket_thuc=ROLLBACK` và `-v sl2=0` để thử hoàn lại và lỗi giữa chừng.
- [x] **Bước 17** — `.claude/commands/kiem-truy-van.md`: gõ `/kiem-truy-van <câu SQL hoặc file .sql>` → bảng ĐẠT/KHÔNG ĐẠT 5 điều (tiền số nguyên + giờ Việt Nam; không xóa khách/đơn/món; đổi cấu trúc chỉ ở schema/migration; UPDATE/DELETE có WHERE; chỉ database `caphego`). Chỉ đọc, không chạy câu SQL.
- [x] **Bước 18** — `docs/api.md`: 22 việc (địa chỉ `/api/v1`, ai được làm, gửi gì, trả gì, lỗi nào), khuôn trả lời `data` / `error {code, message tiếng Việt, details}`, tiền do server tính, chưa chia trang; thêm việc 21 `GET /shop` (giờ mở cửa 6:30–21:00 từ cấu hình) và việc 22 đổi trạng thái đơn (UC15 mới). `docs/adr/0003-dang-nhap.md`: mã email cho cả 3 vai trò, access 15 phút + refresh 30 ngày, thực đơn xem không cần đăng nhập. Sửa `docs/erd.md` (bỏ `awaiting_payment`, dùng `payment_status` suy ra), `docs/use-case.md` + `.puml` (UC15), `CLAUDE.md` §5. Chưa viết mã.
- [ ] **Bước 19** — _(chờ người dùng quyết định: ví dụ màn hình chi tiết món, chọn size/đá/đường, đặt hàng/thanh toán, lưu giỏ hàng, ...)_

## Vấn đề đang mở

- Sau khi gộp, `lib/main.dart` và test cũ của app Nhà Cà Phê bị thay bằng bản CàPhê Go (quy tắc: trùng thì giữ bản trong `app/`). Màn Menu/Giỏ hàng vẫn còn nhưng chưa được mở từ `main.dart` và chưa có test — bản cũ xem ở commit `6023d57`.
- `android/.../kotlin/com/example/coffee_shop/MainActivity.kt` (từ dự án gốc) thừa, không được dùng (app dùng `com.caphego.caphe_go`).
- `macos/`, `web/` lấy từ dự án gốc, cấu hình vẫn mang tên `coffee_shop`.
- `app/README.md` vẫn là mẫu mặc định của Flutter (README gốc repo đã có).
- Thiết bị chạy app chưa rõ (mẫu yêu cầu việc 4 còn chỗ trống) — `apiBaseUrl` đang để mặc định máy ảo Android; iOS/điện thoại thật cần đổi (xem nhật ký mục 11).
- Bản release Android chưa có quyền INTERNET và chưa có địa chỉ https — chỉ bản debug gọi được server.
- Đơn đặt trước chưa được lưu hay gửi đi đâu (chỉ hiện SnackBar). Số lượng đang chọn mất khi tắt app. Dòng tổng chỉ để xem, chưa có nút đặt cả giỏ. Ô giờ lấy chưa chặn ngoài giờ mở cửa (7:00–22:00). Hộp chọn giờ hiển thị tiếng Anh một phần (chưa bật flutter_localizations).
- `docs/use-case.md` (mục Để sau) vẫn xếp "thông báo đẩy" là để sau, trong khi `docs/kien-truc.md` đã có khối báo về điện thoại — cần thống nhất. Hãng gửi email và cách xác nhận tiền VietQR chưa chọn.
- `docs/erd.md`: nhiều chỗ [ĐOÁN] chờ chốt (trạng thái đơn, luật voucher/điểm, xóa tài khoản giữ dòng + xóa trắng email, giá size = giá gốc + tiền cộng thêm). Sơ đồ Mermaid chưa được xem hiển thị. Cất token ở Keychain/Keystore cần thêm gói: phải hỏi trước.
- Container tự chạy lại sau khi khởi động máy chỉ khi Docker Desktop được bật lúc đăng nhập (chưa kiểm tra). Server `api/` chưa nối vào database. Adminer không có healthcheck riêng.
- Database: `schema.sql` là một file tạo bảng, chưa chia thành migration trong `api/db/migrations`; các chỗ [ĐOÁN] của ERD (trạng thái đơn, luật điểm 10.000đ = 1 điểm, 1 điểm = 1.000đ…) đã thành bảng thật. Bảng `users` chưa có cột tên. Câu kiểm tra dữ liệu mẫu chỉ nằm ở thư mục tạm, chưa có test tự động trong repo.
- `docs/du-lieu/cau-hoi.sql`: đề bài nói đơn "pending" nhưng schema không có trạng thái này — đang hiểu là `placed`, chờ chủ quán chốt. Câu 1 tính tiền món trước khi trừ voucher/điểm (giảm giá nằm ở cả đơn), chưa có cách chia giảm giá về từng nhóm món. Dữ liệu mẫu không có món nào đủ 5 ly nên câu 2 ra 0 dòng.
- Migration: `caphego-db` đã chạy 002 (có cột `note`) nhưng `schema.sql` chưa có → database tạo mới từ `schema.sql` phải chạy thêm `002…up.sql`. Chưa có migration 001, chưa có bảng ghi migration nào đã chạy (chạy 002 hai lần thì báo lỗi "đã có cột", không đổi gì). Chưa thử INSERT đơn không có note.
- `tao-don.sql` cộng điểm ngay lúc đặt (theo đề bài), còn dữ liệu mẫu cộng khi khách đã nhận món — cần chủ quán chốt một cách. `caphego-db` hiện có thêm đơn CPG-0006 (id 8) của Lan, Lan còn 12 điểm; nạp lại dữ liệu mẫu thì về 5 đơn.
- `/kiem-truy-van`: "không chạy SQL" chỉ là luật viết trong lệnh; `allowed-tools` (Read, Grep, Glob) chỉ cho đọc khỏi hỏi, không chặn Bash. Muốn chặn hẳn phải thêm luật vào `.claude/settings.json` (cần người dùng đồng ý). Mới thử với 1 file đạt cả 5 điều, chưa thử câu KHÔNG ĐẠT.
- Sau Bước 18: banner app vẫn ghi "Mở cửa 7:00 – 22:00" (`app/lib/main.dart:248`) trong khi tài liệu chốt 6:30–21:00 — sửa khi app lấy giờ từ `GET /api/v1/shop`. `docs/dac-ta/man-hinh.md` chưa có màn cho nhân viên bấm "Đang pha / Xong" (UC15); man-hinh và ERD vẫn ghi nguồn UC01–UC14. Chưa có cách ghi `paid_at` (xác nhận tiền VietQR còn ở Để sau) nên đơn VietQR chưa pha/giao được. Id tùy chọn trong ví dụ đặt đơn của `docs/api.md` suy theo thứ tự dữ liệu mẫu, chưa tra trên database (Docker tắt).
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
| 2026-12-07 | Bước 7: `.claude/settings.json` + ADR 0001 | `jq` đọc được (16/14/4 quy tắc); settings.json được Git theo dõi, settings.local.json bị chặn |
| 2026-12-07 | Bước 8: theme.dart, config.dart, /health ở chân màn, Android debug cleartext; server Express | `flutter analyze` 3 info cũ; `flutter test` 18/18 pass; `npm install` 0 lỗ hổng; `npm test` 2/2 pass; manifest gộp: debug có `usesCleartextTraffic=true`, release không |
| 2026-12-07 | Bước 9: `npm run dev` trong Terminal riêng | `curl http://localhost:3000/api/v1/health` → `{"data":{"status":"ok"}}`; server nghe `*:3000` |
| 2026-12-16 | Bước 2: đổi import sang `material_ui` ở 3 file cũ (commit `ceebff1`) | `flutter analyze`: No issues found (hết 3 info); `flutter test` 18/18 pass. Không chạy app: 3 màn này chưa được `main.dart` mở |
| 2026-12-17 | Bước 10: use-case, đặc tả màn hình, kiến trúc (`docs/kien-truc.md`), ADR 0002 chọn công nghệ, CLAUDE.md chỉ đường | Chỉ đổi tài liệu. `flutter analyze`: No issues found; `flutter test` 18/18 pass; không có file `api/` đổi nên không chạy `npm test` |
| 2026-12-17 | Bước 11: `docs/erd.md` — 12 bảng, sơ đồ Mermaid, dữ liệu nằm ở điện thoại hay server, những thứ app không được tự tính | Chỉ đổi tài liệu. `flutter analyze`: No issues found; `flutter test` 18/18 pass; không đổi `api/` nên không chạy `npm test`. Sơ đồ Mermaid: chưa kiểm tra hiển thị (máy không có công cụ vẽ) |
| 2026-12-17 | Bước 12: `docker-compose.yml` (PostgreSQL 16.4 `caphego-db` + Adminer), `.env.example` ở gốc, `.env` có mật khẩu thử | `docker compose up -d --wait`: caphego-db healthy, Adminer chạy (HTTP 200); `select version()` = PostgreSQL 16.4; cổng chỉ nghe ở 127.0.0.1:5432 và 127.0.0.1:8080; tạo bảng thử → `down` → `up` → dữ liệu còn (đã xóa bảng thử); `.env` bị Git chặn; `flutter analyze` No issues; `flutter test` 18/18 pass; không đổi `api/` |
| 2026-12-17 | Bước 13: `api/db/schema.sql` (12 bảng + luật chặn) nạp vào caphego-db; `api/db/seeds/001_du_lieu_mau.sql`; README lệnh nạp | Thử phá (trong giao dịch rồi hoàn lại): số lượng 0, trạng thái lạ, tổng sai, khách không tồn tại → bị chặn lần lượt bởi `order_items_quantity_check`, `orders_status_check`, `orders_total_matches_check`, `orders_user_id_fkey`. Nạp dữ liệu mẫu 2 lần liền: số dòng giống hệt (users 4, products 20, product_options 120, orders 5, order_items 8, vouchers 3, point_history 2…), id bắt đầu lại từ 1; tiền, điểm, lượt voucher đều khớp. `flutter analyze` No issues; `flutter test` 18/18; `npm test` 2/2 |
| 2026-12-17 | Bước 14: `docs/du-lieu/cau-hoi.sql` — 4 câu SELECT (doanh thu hôm nay theo nhóm, 5 món bán chạy 7 ngày, đơn placed chờ > 10 phút, khách chưa đặt đơn) | Chạy bằng psql ở chế độ chỉ đọc (`default_transaction_read_only=on`): câu 1 ra Cà phê 109.000 / Trà 90.000 / Bánh 15.000 (khớp tính tay đơn 3–5); câu 2 ra 0 dòng (không món nào ≥ 5 ly), hạ ngưỡng còn 2 thì ra Trà đào + Bạc xỉu, Matcha của đơn hủy bị bỏ đúng; câu 3 ra CPG-0005; câu 4 ra bao@example.com. `flutter analyze` No issues; `flutter test` 18/18; `npm test` 2/2 |
| 2026-12-17 | Bước 15: migration 002 thêm `orders.note` (up/down) | Chạy up → down → up trên caphego-db: `\d orders` có/không/có cột `note text` cho phép rỗng; `orders` giữ 5 dòng cả ba lần; `pg_dump -s -t orders` trước 002 và sau down giống hệt. `flutter analyze` No issues; `flutter test` 18/18; `npm test` 2/2 |
| 2026-12-17 | Bước 16: `docs/du-lieu/tao-don.sql` tạo đơn trong một giao dịch | Lần 1 (ROLLBACK): 5/8/2 → 5/8/2 ĐẠT; lần 2 (món 2 số lượng 0, bị `order_items_quantity_check` chặn, ROLLBACK): 5/8/2 → 5/8/2 ĐẠT; lần 3 (COMMIT): 5/8/2 → 6/10/3 ĐẠT — CPG-0006, 105.000 − 20.000 = 85.000đ, +8 điểm (4 → 12). `flutter analyze` No issues; `flutter test` 18/18; `npm test` 2/2 |
| 2026-12-17 | Bước 17: lệnh `/kiem-truy-van` (soát SQL theo 5 điều, chỉ đọc) | Thử `/kiem-truy-van docs/du-lieu/tao-don.sql`: in bảng 5 dòng, cả 5 ĐẠT, không chạy psql. Chưa thử câu KHÔNG ĐẠT. `flutter analyze` No issues; `flutter test` 18/18; `npm test` 2/2 |
| 2026-12-18 | Bước 18: `docs/api.md` (22 việc), ADR 0003 đăng nhập, UC15 đánh dấu đang pha / xong; sửa ERD, use-case, CLAUDE.md §5 | Chỉ đổi tài liệu, đã được người dùng duyệt nội dung. `flutter analyze` No issues; `flutter test` 18/18; không đổi `api/` nên không chạy `npm test`. Id tùy chọn trong ví dụ chưa tra trên database (Docker tắt); sơ đồ `use-case.puml` chưa xem hiển thị |
