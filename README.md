# CàPhê Go

Ứng dụng đặt trước cà phê: app Flutter + máy chủ API.

## Cấu trúc thư mục

- `app/` — ứng dụng Flutter (giao diện điện thoại: menu, chọn số lượng, đặt trước).
- `api/` — máy chủ API cho app.
- `api/src/` — mã nguồn máy chủ (định tuyến, xử lý yêu cầu).
- `api/db/migrations/` — các bước tạo/sửa bảng cơ sở dữ liệu, chạy theo thứ tự.
- `api/db/seeds/` — dữ liệu mẫu nạp sẵn vào cơ sở dữ liệu (vd: danh sách món).
- `api/tests/` — kiểm thử tự động cho máy chủ.
- `docs/` — tài liệu chung của dự án.
- `docs/dac-ta/` — đặc tả tính năng: app cần làm gì, quy tắc nghiệp vụ.
- `docs/adr/` — ghi lại các quyết định kỹ thuật quan trọng và lý do (Architecture Decision Record).
- `docs/ban-giao/` — tài liệu bàn giao (hiện đang trống).
- `docs/van-hanh.md`, `docs/tai-khoan.md`, `docs/viec-con-lai.md` — vận hành, tài khoản, việc chưa làm.
- `scripts/` — sao lưu và khôi phục database.
- `.claude/` — cấu hình Claude Code dùng chung cho cả nhóm.
- `.claude/commands/` — lệnh tắt tự viết (gõ `/tên-lệnh` trong Claude Code).
- `.claude/skills/` — kỹ năng: bộ hướng dẫn Claude tự dùng khi gặp việc phù hợp.
- `.claude/agents/` — trợ lý con chuyên một việc (vd: soát code, viết test).

## Cần cài trước

| Công cụ | Bản | Kiểm bằng |
|---|---|---|
| Git | bất kỳ | `git --version` |
| Docker Desktop (đang mở) | bất kỳ | `docker version` |
| Node.js | 22.9 trở lên | `node -v` |
| Flutter | 3.50.1 | `flutter --version` |
| Android Studio (máy ảo Android), Xcode (máy ảo iPhone, chỉ trên Mac) | — | `flutter doctor` |

Hai file Firebase không nằm trong Git, phải xin người quản lý dự án (xem [docs/tai-khoan.md](docs/tai-khoan.md)):

- `app/android/app/google-services.json`: thiếu thì **không build được Android**.
- `app/ios/Runner/GoogleService-Info.plist`: thiếu thì không build được iOS.

## Chạy trên máy, lần đầu

Mọi lệnh bắt đầu từ thư mục gốc của repo.

### 1. Database

```sh
cp .env.example .env          # rồi mở .env, đổi POSTGRES_PASSWORD
docker compose up -d --wait db adminer
```

Chỉ bật `db` và `adminer` (xem dữ liệu ở http://localhost:8080). Gõ thiếu hai tên này thì Docker bật cả máy chủ API và chiếm cổng 3000.

Tạo bảng (chỉ **một lần** trên database trống), chạy migration, nạp dữ liệu mẫu:

```sh
for f in api/db/schema.sql api/db/migrations/*.up.sql api/db/seeds/001_du_lieu_mau.sql; do
  docker compose exec -T db sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -q -v ON_ERROR_STOP=1' < "$f"
done
```

File seed **xóa sạch dữ liệu** rồi nạp lại. Đừng chạy nó trên database thật. Không chạy `docker compose down -v`: chữ `-v` xóa luôn dữ liệu.

Dữ liệu mẫu: 4 nhóm, 20 món, chủ quán `chu.quan@example.com`, nhân viên `nhan.vien@example.com`, khách `lan@example.com` và `bao@example.com`, 3 voucher (`GIAM20K`, `HETHAN10`, `HETLUOT`).

### 2. Máy chủ API

```sh
cp api/.env.example api/.env
openssl rand -hex 32          # chép kết quả vào AUTH_SECRET trong api/.env
```

Trong `api/.env`, sửa `DATABASE_URL` cho khớp mật khẩu ở bước 1. Để `EMAIL_MODE=file`. `FIREBASE_KEY_PATH` để trống nếu không cần thông báo đẩy.

```sh
cd api
npm ci
npm run dev
```

Mở cửa sổ Terminal khác:

```sh
curl http://localhost:3000/api/v1/health      # {"data":{"status":"ok"}}
```

Danh sách API: http://localhost:3000/docs

### 3. App

```sh
cd app
flutter pub get
```

Android:

```sh
flutter emulators --launch Medium_Phone_API_37.0     # tên máy ảo của bạn: flutter emulators
flutter run -d emulator-5554 --dart-define-from-file=env/dev.json
```

iPhone (máy ảo):

```sh
xcrun simctl list devices available
flutter run -d "iPhone 17 Pro"
```

Điện thoại thật cùng Wi-Fi (bản chạy thử): thay `<IP-máy-tính>` bằng địa chỉ của máy đang chạy server.

```sh
flutter run -d <mã-thiết-bị> --dart-define=API_BASE_URL=http://<IP-máy-tính>:3000/api/v1
```

### 4. Đăng nhập

Nhập email trong app, rồi lấy mã 6 số trong hộp thư giả (chế độ `file`):

```sh
cat "api/.dev-mailbox/$(ls -t api/.dev-mailbox | head -1)"
```

## Chạy lại những lần sau

```sh
docker compose up -d --wait db adminer
cd api && npm run dev
# Terminal khác:
cd app && flutter run -d emulator-5554 --dart-define-from-file=env/dev.json
```

## Kiểm thử

App:

```sh
cd app && flutter analyze && flutter test
```

Server. Test có ghi và xóa dữ liệu, nên dùng database riêng, **không** trỏ vào database thật:

```sh
docker compose exec -T db sh -c 'createdb -U "$POSTGRES_USER" caphego_test'      # một lần
for f in api/db/schema.sql api/db/migrations/*.up.sql api/db/seeds/001_du_lieu_mau.sql; do
  docker compose exec -T db sh -c 'psql -U "$POSTGRES_USER" -d caphego_test -q -v ON_ERROR_STOP=1' < "$f"
done
cd api && DATABASE_URL='postgres://caphego:<mật khẩu>@127.0.0.1:5432/caphego_test' npm test
```

GitHub tự chạy kiểm thử khi push: `.github/workflows/api.yml` và `app.yml`.
