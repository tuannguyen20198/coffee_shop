# ADR 0001 — Quyền của Claude Code trong dự án (`.claude/settings.json`)

- **Ngày:** 07/12/2026
- **Trạng thái:** Đã áp dụng
- **File:** [`.claude/settings.json`](../../.claude/settings.json) — dùng chung cho cả nhóm, được commit lên Git.
  Cài đặt riêng từng máy để ở `.claude/settings.local.json` (đã bị `.gitignore` chặn).

## Quyết định

Claude được **tự chạy** các lệnh chỉ đọc/kiểm tra và **tự sửa file** trong vài thư mục mã nguồn; **phải hỏi** trước khi cài gói, bật/tắt dịch vụ, commit, push hay xoá; **không được đọc** file bí mật.

## Cách đọc một quy tắc

| Cú pháp | Nghĩa |
|---|---|
| `Bash(git diff *)` | Lệnh bắt đầu bằng `git diff`, có hoặc không có phần sau (`git diff`, `git diff app/`). Dấu **cách trước `*`** là ranh giới từ. |
| `Edit(/app/lib/**)` | Sửa/tạo/ghi đè mọi file trong `app/lib/` và thư mục con. `/` đầu = tính từ **gốc dự án** (nơi có `.claude/`). `**` = mọi cấp thư mục. |
| `Read(/.env)` | Đọc file `.env` ở gốc dự án. |

**Thứ tự ưu tiên:** `deny` (chặn) > `ask` (hỏi) > `allow` (tự chạy). Lệnh không khớp quy tắc nào → Claude Code hỏi như bình thường. Lệnh ghép (`a && b`, `a | b`) được tách ra, **từng phần** phải được phép.

## Giải thích từng dòng

### `allow` — tự chạy, không hỏi

| Dòng | Cho phép | Ghi chú |
|---|---|---|
| `Bash(flutter analyze *)` | Soi lỗi code Flutter | Chỉ đọc |
| `Bash(flutter test *)` | Chạy test Flutter | Chỉ chạy test |
| `Bash(dart format *)` | Định dạng lại code Dart | Có ghi file, nhưng chỉ đổi khoảng trắng/xuống dòng |
| `Bash(npm test *)` | Chạy test server | Chạy script `test` trong `package.json` |
| `Bash(git status *)` | Xem trạng thái Git | Chỉ đọc |
| `Bash(git diff *)` | Xem thay đổi | Chỉ đọc |
| `Bash(npm run dev *)` | Bật server chế độ phát triển | Chạy script `dev` trong `package.json` |
| `Bash(docker compose ps *)` | Xem container đang chạy | Chỉ đọc |
| `Bash(docker compose logs *)` | Xem log container | Chỉ đọc |
| `Edit(/app/lib/**)` | Sửa code app | |
| `Edit(/app/test/**)` | Sửa test app | |
| `Edit(/api/src/**)` | Sửa code server | |
| `Edit(/api/db/**)` | Sửa migration + seed | Gồm `api/db/migrations/` và `api/db/seeds/` |
| `Edit(/api/tests/**)` | Sửa test server | |
| `Edit(/docs/**)` | Sửa tài liệu ở `docs/` gốc | **Không** gồm `app/docs/` (PROGRESS.md) — sửa ở đó vẫn hỏi |
| `Edit(/.claude/commands/**)` | Viết lệnh tắt `/tên-lệnh` | **Không** gồm `.claude/settings.json` |

### `ask` — luôn hỏi trước

| Dòng | Vì sao hỏi |
|---|---|
| `Bash(flutter pub add *)` | Thêm gói vào app |
| `Bash(npm install *)`, `Bash(npm i *)`, `Bash(npm add *)` | Cài gói cho server. `npm i`, `npm add` là tên gọi tắt của `npm install` — thiếu hai dòng này thì Claude gõ tắt sẽ lọt |
| `Bash(docker compose up *)` | Bật dịch vụ |
| `Bash(docker compose down *)` | Tắt dịch vụ (có thể xoá dữ liệu nếu kèm `-v`) |
| `Bash(git commit *)` | Lưu mốc thay đổi |
| `Bash(git push *)` | Đẩy lên GitHub — người khác thấy ngay |
| `Bash(rm *)`, `Bash(rmdir *)`, `Bash(unlink *)` | Xoá file/thư mục |
| `Bash(git rm *)` | Xoá file khỏi Git và ổ đĩa |
| `Bash(git clean *)` | Xoá mọi file chưa được Git theo dõi |
| `Bash(find * -delete *)` | `find ... -delete` xoá hàng loạt |

### `deny` — chặn đọc

| Dòng | Chặn |
|---|---|
| `Read(/api/.env)` | Biến môi trường/bí mật của server |
| `Read(/.env)` | `.env` ở gốc |
| `Read(**/key.properties)` | Mật khẩu khoá ký Android, ở **mọi** thư mục |
| `Read(**/*.jks)` | File khoá ký Android, ở **mọi** thư mục |

## Dòng nào viết sai sẽ cho phép NHIỀU hơn ý muốn

1. **`Bash(npm test *)` viết thành `Bash(npm *)`** → Claude tự chạy được `npm publish`, `npm run <bất kỳ>`, `npm uninstall`… Riêng `npm install`/`i`/`add` vẫn hỏi nhờ `ask` (ask thắng allow), nhưng mọi lệnh npm khác thì không.
2. **Bỏ dấu cách trước `*`**, ví dụ `Bash(npm run dev*)` → khớp luôn `npm run devtools`, `npm run dev-reset-db`… (bất kỳ script nào **bắt đầu bằng** `dev`).
3. **`Bash(git status *)`/`Bash(git diff *)` gộp thành `Bash(git *)`** → `git commit`/`git push`/`git rm`/`git clean` vẫn hỏi (nhờ `ask`), nhưng `git reset --hard`, `git checkout -- .`, `git stash drop`, `git branch -D` sẽ **tự chạy** và có thể làm mất code.
4. **`docker compose ps/logs` gộp thành `Bash(docker compose *)`** → tự chạy `docker compose rm`, `exec`, `restart`, `kill`… (chỉ `up`/`down` còn hỏi).
5. **`Edit(/.claude/commands/**)` viết thành `Edit(/.claude/**)`** → Claude **tự sửa được `.claude/settings.json`**, tức tự nới quyền cho chính mình. Đây là dòng nguy hiểm nhất.
6. **`Edit(/api/src/**)` … gộp thành `Edit(/api/**)`** → Claude tự ghi được `api/.env` (bí mật), `api/package.json` (đổi script `test`/`dev` thành lệnh khác rồi tự chạy qua `npm test *`), và `node_modules/`.
7. **Bỏ `/` đầu đường dẫn**, ví dụ `Edit(docs/**)` hay `Read(.env)` → đường dẫn tính theo **thư mục Claude đang đứng**, không phải gốc dự án. Mở Claude trong `app/` thì `Read(.env)` chỉ chặn `app/.env`, còn `.env` ở gốc **không được bảo vệ**. (Với `Edit` thì ngược lại: có thể cho sửa nhầm `app/docs/`.)
8. **`Edit(/app/lib/**)` viết thành `Edit(/app/**)`** → tự sửa được `app/pubspec.yaml` (thêm gói mà không qua `flutter pub add`), `app/android/` (đổi quyền mạng, cấu hình ký).
9. **Xoá một dòng `ask`** → lệnh đó rơi về chế độ mặc định. Ở chế độ thường Claude vẫn hỏi, nhưng ở chế độ tự động (`auto`/`acceptEdits`) có thể không hỏi nữa. Giữ `ask` là để chắc chắn luôn hỏi ở mọi chế độ.

## Giới hạn cần biết

- `Read(...)` chặn **công cụ đọc file của Claude** (Read, Grep, Glob). Một lệnh shell như `cat api/.env` đi qua công cụ Bash; quy tắc Read không phải hàng rào tuyệt đối cho mọi chương trình. Muốn chặn chắc chắn ở mức hệ điều hành, bật thêm `sandbox` (cấu hình ở settings riêng từng máy).
- `Read(/api/.env)` **không** chặn `api/.env.local`, `api/.env.production`. Nếu sau này có các file đó, thêm `Read(/api/.env.*)` — nhớ tránh chặn nhầm `api/.env.example`.
- `Bash(rm *)` chỉ khớp lệnh **bắt đầu bằng** `rm`. Xoá bằng cách khác (vd: `mv file /tmp`, script Node) không bị bắt. Ở chế độ thường những lệnh lạ đó vẫn hỏi vì không nằm trong `allow`.
- Thư mục mới tạo sau khi mở phiên có thể cần khởi động lại Claude Code (hoặc mở `/permissions`) để nạp file này.

## Kiểm tra đã làm

- `jq` đọc được file: 16 `allow`, 14 `ask`, 4 `deny` — JSON hợp lệ.
- `git check-ignore`: `.claude/settings.json` **được** Git theo dõi; `.claude/settings.local.json` **bị chặn** — đúng ý.
- Xem các quyền đang có hiệu lực: gõ `/permissions` trong Claude Code.
