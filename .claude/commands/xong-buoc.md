---
description: Chốt một bước trong PROGRESS — kiểm tra, soát điều cấm, ghi nhật ký, rồi commit + push (có hỏi)
argument-hint: "[số bước, vd 10 — bỏ trống thì lấy bước đang làm trong PROGRESS]"
---

Chốt bước $ARGUMENTS của dự án CàPhê Go. Làm đúng thứ tự, mọi lệnh chạy từ gốc repo.
Gặp lỗi ở bước nào thì DỪNG ở bước đó, không làm tiếp các bước sau.

## 1. Xác định bước

- Đọc `app/docs/PROGRESS.md`. Nếu `$ARGUMENTS` trống, lấy bước ở dòng "Đang ở" / "Bước tiếp theo".
- Chạy `git status --short` và `git diff --stat` để biết bước này đã đổi những file nào.
- Không có thay đổi nào (kể cả commit chưa push) → báo "không có gì để chốt" rồi dừng.
- Báo 1 dòng: "Chốt Bước N — <tên bước>, đổi <số> file".

## 2. Kiểm tra

- Trong `app/`: `flutter analyze` (không được có error/warning mới) và `flutter test` (tất cả pass).
- Có file trong `api/` bị đổi → chạy thêm `npm test` trong `api/`.
- Không chạy `flutter run` và không bật server; bước có UI thì nhắc người dùng tự xem trên máy ảo.
- Nếu có lỗi: KHÔNG đánh dấu xong, KHÔNG commit. Ghi lỗi vào mục "Vấn đề đang mở" của PROGRESS, dán lỗi cho người dùng rồi dừng.

## 3. Soát điều cấm (theo `CLAUDE.md` ở gốc) trên phần diff

- App có tính tiền, giảm giá hay điểm thưởng ở chỗ mới không?
- Có bí mật (mật khẩu, khoá, token) bị ghi vào mã không?
- Có sửa `app/android/` hoặc `app/ios/` mà người dùng chưa đồng ý không?
- Có thêm gói mới vào `pubspec.yaml` / `package.json` mà người dùng chưa đồng ý không?
- Vi phạm → liệt kê kèm `file:dòng`, hỏi người dùng sửa hay giữ, chưa làm tiếp.

## 4. Ghi chú (gộp vào cùng commit, không tách commit docs riêng)

- `app/docs/PROGRESS.md`: đánh `[x]` bước này; sửa "Đang ở", "Bước tiếp theo"; bỏ khỏi "Vấn đề đang mở" những gì bước này đã giải quyết.
- Thêm 1 dòng vào bảng "Nhật ký": ngày hôm nay (YYYY-MM-DD), việc đã làm, kết quả kiểm tra (số test pass, analyze).
- Thêm/đổi file hoặc lệnh chạy → cập nhật mục cấu trúc / lệnh trong `app/CLAUDE.md` hoặc `CLAUDE.md` gốc.
- Chỉ ghi những gì đã thật sự làm và kiểm tra; chưa chắc thì ghi "chưa kiểm tra".

## 5. Commit + push

- Soạn 1 commit cho cả bước: tiếng Việt, bắt đầu bằng `feat:` / `fix:` / `docs:` / `test:` / `refactor:` / `chore:`.
- Liệt kê file sẽ commit và message, hỏi người dùng duyệt trước khi `git commit` rồi `git push`.
- Không commit `build/`, `.dart_tool/`, `node_modules/`, `.env`, `*.jks`, `key.properties`.

## 6. Báo cáo

Tối đa 5 dòng: bước đã chốt, kết quả kiểm tra, mã commit, bước tiếp theo theo PROGRESS.
