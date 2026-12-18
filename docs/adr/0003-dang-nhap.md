# ADR 0003 — Cách đăng nhập và giữ đăng nhập

- **Ngày:** 18/12/2026
- **Trạng thái:** Đã chốt (người dùng duyệt)
- **Liên quan:** [docs/api.md](../api.md) (việc 1–5, 7, 21), [docs/erd.md](../erd.md) (`otp_codes`, `refresh_tokens`), UC01, UC02, UC03

## Bối cảnh

- UC01 đã chốt cách vào app: nhập email, nhận **mã 6 số** qua email, nhập mã. Không có mật khẩu.
- Sau khi vào được, app cần một thứ để chứng minh "tôi là ai" ở mỗi lần gọi server mà không bắt khách nhập mã lại.
- Còn bỏ ngỏ: nhân viên, chủ quán đăng nhập thế nào; xem thực đơn có cần đăng nhập không (UC03).

## Các lựa chọn đã cân nhắc

| Lựa chọn | Vì sao không chọn / có chọn |
|---|---|
| Một vé dài hạn duy nhất (sống vài tháng) | Đơn giản, nhưng lộ vé là người khác dùng được rất lâu, và server khó thu hồi nếu không tra sổ mỗi lần |
| Phiên lưu ở server (session + cookie) | Hợp với web, không hợp với app điện thoại; mỗi lần gọi đều phải tra sổ phiên |
| **Hai vé: vé ngắn (`access_token`) + vé dài (`refresh_token`)** | **Chọn.** Vé ngắn lộ ra cũng chỉ dùng được ít phút; vé dài nằm trong sổ `refresh_tokens` nên thu hồi được ngay |

## Quyết định

1. **Vào app bằng mã email** (UC01), dùng cho **cả ba vai trò**: khách, nhân viên, chủ quán.
   Server phân quyền theo `users.role`; tài khoản nhân viên, chủ quán do quán tạo sẵn, không tự đăng ký thành nhân viên được.
2. **Vé ngắn `access_token`:** sống **15 phút**, gửi kèm mỗi lần gọi: `Authorization: Bearer <access_token>`.
   Server kiểm tra chữ ký vé, không cần tra sổ. Hết hạn → 401 `UNAUTHENTICATED`.
3. **Vé dài `refresh_token`:** sống **30 ngày**, chỉ dùng để xin cặp vé mới (`POST /api/v1/auth/refresh`).
   - Mỗi lần xin vé mới: cấp vé dài mới, **hủy vé cũ** (`refresh_tokens.revoked_at`). Vé cũ bị dùng lại → từ chối.
   - Sổ chỉ lưu bản đã xáo (`token_hash`), không lưu vé gốc.
4. **Đăng xuất** hủy vé dài của máy đó. **Xóa tài khoản** (UC02) hủy mọi vé của người đó.
5. **Không cần đăng nhập** để xem thực đơn (`GET /api/v1/menu`) và thông tin quán (`GET /api/v1/shop`):
   khách mở app lần đầu thấy món ngay, tới lúc đặt đơn mới phải đăng nhập.
6. App cất vé ở két sắt của máy (Keychain / Keystore). Cần thêm gói cho app: **phải hỏi người dùng trước** (CLAUDE.md §7).

## Được và mất

| Được | Mất |
|---|---|
| Lộ vé ngắn chỉ nguy hiểm vài phút | App phải tự xin vé mới khi gặp 401 rồi gọi lại |
| Thu hồi được ngay (mất máy, đăng xuất, xóa tài khoản) | Server phải giữ khóa ký vé bí mật (để trong `api/.env`, không ghi vào mã) |
| Khách xem thực đơn không bị chặn ở màn đăng nhập | Thực đơn và giá công khai cho ai cũng xem được |

## Còn cần hỏi chủ quán

- Mã 6 số hết hạn sau bao lâu, nhập sai tối đa mấy lần, chờ bao lâu mới được gửi lại mã (UC01).
- Thời hạn 15 phút / 30 ngày là đề xuất, chưa có yêu cầu riêng của quán.
