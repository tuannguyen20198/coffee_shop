# Tài khoản, khóa và nơi cất

**Chỉ ghi tên. Không bao giờ ghi giá trị mật khẩu, khóa hay địa chỉ có mật khẩu vào file này.**

| Dịch vụ | Dùng làm gì | Ai đứng tên | Tên biến hoặc khóa | Cất ở đâu |
|---|---|---|---|---|
| GitHub (repo) | Giữ mã nguồn, chạy Actions | | khóa SSH | Máy lập trình |
| GitHub Secrets | Ký và build `.aab` | | `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_PASSWORD`, `KEY_ALIAS`, `GOOGLE_SERVICES_JSON_BASE64` | Settings → Secrets and variables → Actions. Đã đặt chưa: chưa rõ |
| Neon | Database trên mạng (project `caphego`) | | `DATABASE_URL` | `api/.env`; bản gốc ở trang Neon |
| PostgreSQL trên máy | Database chạy thử | | `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB` | `.env` ở gốc repo |
| Máy chủ API | Ký vé đăng nhập | | `AUTH_SECRET` | `api/.env` |
| Gửi email (SMTP) | Gửi mã đăng nhập | | `SMTP_HOST`, `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM` | `api/.env`. Hãng và hộp thư nào: chưa rõ |
| Firebase (máy chủ) | Gửi thông báo đẩy | | `FIREBASE_KEY_PATH` → `api/firebase-key.json` | Máy lập trình; tải lại ở Firebase Console |
| Firebase (app) | Nhận thông báo đẩy | | `google-services.json`, `GoogleService-Info.plist` | `app/android/app/`, `app/ios/Runner/`. Tên project: chưa rõ |
| Khóa ký Android | Ký bản phát hành | | keystore `caphego-upload.jks`, `storePassword`, `keyPassword`, `keyAlias`, `storeFile` | Thư mục cá nhân của người build, ngoài repo; `app/android/key.properties`. Nơi cất bản dự phòng và mật khẩu: chưa rõ |
| Google Play Console | Phát hành app Android | | chưa rõ | chưa rõ |
| Apple Developer | Phát hành iOS, khóa `.p8` | chưa đăng ký | — | — |
| Railway | Chạy máy chủ (dự định) | chưa rõ có tài khoản chưa | — | — |

Mất keystore hoặc mật khẩu thì không ký được bản cập nhật bằng khóa đó. Giữ ít nhất một bản dự phòng ngoài máy lập trình.
