# CLAUDE.md — CàPhê Go (gốc repo)

Quy tắc chung cho cả repo. Quy tắc riêng của app Flutter: [app/CLAUDE.md](app/CLAUDE.md).

## 1. Dự án là gì

- **CàPhê Go**: app đặt trước cà phê — khách xem thực đơn, chọn số lượng, đặt trước rồi đến lấy.
- `app/`: app Flutter (đăng nhập bằng mã email, 4 tab, Trang chủ lưới món, Chi tiết món; các màn khác tạm chỉ hiện tên).
- `api/`: máy chủ Node + Express cho app: health, đăng nhập (việc 1–6), thực đơn và đơn hàng (việc 7–12, 14, 22–24 trong `docs/api.md`), thông báo đẩy (việc 25, 26, mục "Thông báo đẩy" cuối `docs/api.md`).
- `docs/`: đặc tả (`dac-ta/`), quyết định kỹ thuật (`adr/`), bàn giao (`ban-giao/`).
- Sơ đồ các khối (app, server, kho dữ liệu, dịch vụ ngoài): [docs/kien-truc.md](docs/kien-truc.md).
- Công nghệ đã chốt ở [docs/adr/](docs/adr/); không tự đề xuất thay thế.
- Sơ đồ dữ liệu (12 bảng, dữ liệu nằm ở điện thoại hay server): [docs/erd.md](docs/erd.md).
- Danh sách API (24 việc, khuôn trả lời, mã lỗi): [docs/api.md](docs/api.md).
- Câu SELECT hỏi dữ liệu (doanh thu, món bán chạy, đơn chờ, khách chưa đặt): [docs/du-lieu/cau-hoi.sql](docs/du-lieu/cau-hoi.sql).
- Tạo đơn mẫu trong một giao dịch (thử ROLLBACK / lỗi giữa chừng / COMMIT): [docs/du-lieu/tao-don.sql](docs/du-lieu/tao-don.sql).
- Người dùng cuối, quy mô, ngày ra mắt: cần tôi bổ sung.

## 2. Công nghệ

- App: Flutter 3.50.1, Dart ^3.14.0; gói: `material_ui`, `http`, `cupertino_icons`, `firebase_core` + `firebase_messaging` + `flutter_local_notifications` (thông báo đẩy Android + iOS, iPhone thật chưa có khóa APNs; Gradle bật desugaring; cần `app/android/app/google-services.json` và `app/ios/Runner/GoogleService-Info.plist`, đã chặn Git).
- Server: Node ≥ 22.9 (máy hiện tại 22.19), Express 5, `pg` (PostgreSQL), `jsonwebtoken` (ký vé), `firebase-admin` (gửi thông báo đẩy, khóa ở `FIREBASE_KEY_PATH`), test bằng `node:test` có sẵn. Cần `DATABASE_URL` và `AUTH_SECRET` trong `api/.env` (mẫu ở `api/.env.example`). Chưa có hãng gửi email: mã 6 số in ra log server (`EMAIL_MODE=console`).
- Cơ sở dữ liệu: PostgreSQL 16.4 trong container `caphego-db` (`docker-compose.yml` ở gốc), dữ liệu ở ổ chứa `caphego-db-data`; Adminer xem dữ liệu ở http://localhost:8080. Chỉ mở ở 127.0.0.1. Cấu trúc 12 bảng: `api/db/schema.sql` (chạy một lần trên database trống); dữ liệu mẫu: `api/db/seeds/001_du_lieu_mau.sql` (xóa sạch rồi nạp lại). Migration ở `api/db/migrations/NNN_ten.up.sql` / `.down.sql` (002 thêm `orders.note`, đã chạy trên caphego-db; 003 thêm bảng `push_tokens`, đã chạy trên caphego-db và Neon; chạy bằng psql như lệnh dưới).
- Thiết bị chạy thử: máy ảo iOS (iPhone 17 Pro) và máy ảo Android `Medium_Phone_API_37.0`.
- Nơi triển khai server (máy chủ thật, https): cần tôi bổ sung.

## 3. Lệnh hay dùng

- App (chạy trong `app/`): `flutter analyze` · `flutter test` · `dart format lib test`.
- Chạy app: `flutter run -d "iPhone 17 Pro"` (không truyền file thì dùng localhost, chỉ bản chạy thử); Android thêm `--dart-define-from-file=env/dev.json`. Bản thật build với `env/prod.json` (điền ở bài 7.4; còn trống thì app hiện câu báo thiếu cấu hình). `app/env/` chỉ chứa địa chỉ công khai, không để bí mật.
- Server (chạy trong `api/`): `npm run dev` (cổng 3000, nghe 0.0.0.0, tự nạp `.env` nếu có) · `npm test` (test cần database chỉ chạy khi có `DATABASE_URL`; nên trỏ vào database thử, test có ghi đơn).
- Thử server: `curl http://localhost:3000/api/v1/health` → `{"data":{"status":"ok"}}`.
- Database (chạy ở gốc, cần `.env` chép từ `.env.example`): `docker compose up -d --wait` · `docker compose ps` · `docker compose down`. **Không** dùng `down -v` (xóa mất dữ liệu).
- Tạo bảng / nạp lại dữ liệu mẫu: `docker compose exec -T db sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -q' < api/db/schema.sql` (hoặc `< api/db/seeds/001_du_lieu_mau.sql`); chi tiết ở README.md.
- Chạy câu hỏi dữ liệu (chỉ đọc): `docker compose exec -T -e PGOPTIONS='-c default_transaction_read_only=on' db sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < docs/du-lieu/cau-hoi.sql`.
- Soát một câu SQL (chỉ đọc, không chạy): `/kiem-truy-van <câu SQL hoặc file .sql>` → bảng ĐẠT/KHÔNG ĐẠT 5 điều.
- Git: `git status` · `git diff`; commit và push luôn hỏi người dùng trước.

## 4. Quy ước mã

- Giao diện, comment, commit message: tiếng Việt. Tên biến/hàm/class/file: tiếng Anh.
- Dart: mỗi màn một file trong `app/lib/screens/`, widget dùng chung ở `widgets.dart`, phần tử quan trọng có `Key` để test.
- JS: CommonJS (`require`), `src/server.js` xuất `app` để test tự mở cổng tạm. Chia 3 thư mục: `src/routes/` (nhận và kiểm dữ liệu), `src/services/` (tính toán, hàm thuần test riêng được), `src/repositories/` (đọc ghi database, SQL luôn dùng `$1`, không ghép chuỗi). Lỗi ném `AppError` trong `src/errors.js`.
- Mỗi tính năng mới có ít nhất 1 test (`app/test/`, `api/tests/*.test.js`); `flutter analyze` không có cảnh báo mới.
- Commit bắt đầu bằng `feat:` / `fix:` / `docs:` / `test:` / `refactor:` / `chore:`; 1 bước = 1 commit.
- Làm API hay màn hình nào thì đọc việc tương ứng trong [docs/use-case.md](docs/use-case.md) trước.

## 5. Quy ước API

- Mọi đường dẫn bắt đầu bằng `/api/v1`; vào và ra đều là JSON.
- Trả thành công: bọc trong `data`, vd `{"data":{"status":"ok"}}`.
- Trả lỗi: `{"error":{"code":"VOUCHER_EXPIRED","message":"<câu tiếng Việt>","details":{…}}}`; `code` tiếng Anh cố định, `message` tiếng Việt hiện thẳng cho người dùng. Mã HTTP và mã lỗi từng việc: [docs/api.md](docs/api.md).
- Tiền gửi/trả là số nguyên đồng; app không gửi giá. Giờ theo ISO 8601 có múi giờ. Danh sách trả đầy đủ, chưa chia trang.
- Xác thực: mã 6 số qua email cho cả 3 vai trò; `Authorization: Bearer <access_token>` (15 phút) + `refresh_token` (30 ngày, đổi vé mới mỗi lần). Thực đơn và thông tin quán xem không cần đăng nhập. Chi tiết: [docs/adr/0003-dang-nhap.md](docs/adr/0003-dang-nhap.md).
- Địa chỉ app gọi tới: biến `API_BASE_URL` lúc build, lấy từ `app/env/dev.json` / `prod.json` (`app/lib/config.dart`, chờ tối đa 5 giây).
- Biến môi trường của server: danh sách và chú thích ở `api/.env.example`; thiếu biến bắt buộc thì server dừng ngay lúc khởi động và báo tên biến (`api/src/env.js`).

## 6. Nhật ký làm việc

- Đầu phiên: đọc [app/docs/PROGRESS.md](app/docs/PROGRESS.md), chạy `git status` + `git log --oneline -5`, báo "đang ở bước X".
- Làm từng bước theo kế hoạch trong PROGRESS: Làm → Kiểm tra → Ghi chú → Commit.
- Xong bước: đánh `[x]`, thêm 1 dòng nhật ký (ngày, việc đã làm, kết quả kiểm tra).
- Lý do và chi tiết từng phiên: `app/docs/NHAT_KY_<ngày>.md`; quyết định lớn: `docs/adr/`.
- Hết phiên mà chưa xong: ghi rõ "đang làm dở ở đâu" trong PROGRESS rồi mới dừng.

## 7. Điều cấm

- Không tính tiền, giảm giá hay điểm thưởng ở app — việc đó do server làm; app chỉ hiển thị số server trả về.
- Không ghi bí mật (mật khẩu, khoá, token) vào mã; để trong `api/.env` (server) và `.env` ở gốc (database) — cả hai đã chặn Git; mẫu ở `.env.example` cùng thư mục.
- Không sửa `app/android/` và `app/ios/` khi chưa hỏi người dùng.
- Không tự thêm gói (`flutter pub add`, `npm install <gói>`, sửa tay `pubspec.yaml`/`package.json`) — hỏi trước.
- Không đọc `.env`, `key.properties`, `*.jks`; không tự nới quyền trong `.claude/settings.json`.
