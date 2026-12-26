# Việc chưa làm

Cập nhật 25/12/2026. Lịch sử chi tiết: [app/docs/PROGRESS.md](../app/docs/PROGRESS.md).

## Trước khi phát hành thật

- [ ] Đưa server lên máy chủ https ([van-hanh.md](van-hanh.md)), rồi điền `app/env/prod.json`.
- [ ] Cách đưa khóa Firebase lên máy chủ (server chỉ đọc từ file).
- [ ] Kiểm bản release Android có quyền INTERNET không: `AndroidManifest.xml` trong `src/main` không khai; chưa kiểm file đã gộp.
- [ ] Tên app còn là `caphe_go`, biểu tượng còn là logo Flutter.
- [ ] Đặt GitHub Secrets và chạy thử job build `.aab`.
- [ ] Sao lưu theo lịch, cất bản sao lưu ngoài máy, diễn tập khôi phục để đo RTO đầy đủ.

## Server

- [ ] Việc 13 (xem điểm), 15–19 (quản lý món, voucher, báo cáo), 21 (thông tin quán).
- [ ] Tự hủy đơn VietQR quá 15 phút; ghi `paid_at` (xác nhận tiền VietQR chưa chọn cách làm).
- [ ] Cộng điểm khi mua.
- [ ] `schema.sql` chưa gồm migration 002, 003; chưa có bảng ghi migration đã chạy.

- [ ] Giới hạn đặt / tra đơn online đang đếm theo IP: sau proxy (Railway) mọi khách chung một IP, cần đặt `trust proxy` đúng trước khi mở cho khách.

## App

- [ ] Màn Chào mừng, Điểm, Thông báo, Quản lý quán mới chỉ có tên.
- [ ] Màn Đơn quán chưa tự cập nhật khi có đơn mới.
- [ ] iOS: chưa thử bấm thông báo giả trên máy ảo. iPhone thật cần Apple Developer (99 USD/năm) và khóa `.p8`.

## Dọn dẹp, tài liệu

- [ ] `CLAUDE.md` còn ghi mã đăng nhập in ra log (`EMAIL_MODE=console`); code hiện dùng `smtp` hoặc `file`.
- [ ] `app/README.md` còn là mẫu Flutter; `MainActivity.kt` thừa trong `com/example/coffee_shop/`; `macos/`, `web/` còn mang tên `coffee_shop`.

## Cần chủ quán quyết

- [ ] Xóa tài khoản khi còn đơn chưa nhận; điểm và voucher còn lại xử lý ra sao.
- [ ] Luật điểm thưởng, voucher; đơn quán có tách theo ngày không.
- [ ] Xem thực đơn có bắt đăng nhập không (ADR 0003 nói không, app đang bắt).
