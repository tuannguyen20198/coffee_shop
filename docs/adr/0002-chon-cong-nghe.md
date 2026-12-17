# ADR 0002 — Chọn công nghệ cho CàPhê Go

- **Ngày:** 17/12/2026
- **Trạng thái:** Đã chốt
- **Sơ đồ các khối:** [docs/kien-truc.md](../kien-truc.md)

## Bối cảnh

Một quán, khoảng 120 ly giờ cao điểm, ba vai trò (khách, nhân viên quầy, chủ
quán). Đăng nhập bằng mã gửi qua email, báo về điện thoại khi món xong, trả tiền
mặt hoặc VietQR. Tiền, giảm giá, điểm **phải do máy chủ tính**, app chỉ hiển
thị. Nhóm nhỏ, cần dễ hiểu, dễ sửa và không bị trói vào một hãng.

## Các lựa chọn đã cân nhắc

| Lựa chọn | Là gì | Vì sao không chọn / có chọn |
|---|---|---|
| **Supabase** | Dịch vụ thuê sẵn: kho dữ liệu, đăng nhập, lưu file | Nhanh lúc đầu, nhưng luật tính tiền phải viết rải ở nhiều chỗ của hãng, khó kiểm tra. Phụ thuộc giá và quy định của hãng |
| **Firebase** | Dịch vụ thuê sẵn của Google | Kho dữ liệu kiểu "hồ sơ rời", khó làm báo cáo ngày và cộng tiền cho chính xác. Càng dùng nhiều càng tốn, khó đoán trước. Rất khó chuyển đi nơi khác |
| **Tự viết máy chủ: Node.js + Express + PostgreSQL + Docker Compose** | Tự làm máy chủ, kho dữ liệu loại phổ biến nhất | **Chọn** |
| App: **Flutter** | Viết một lần, chạy cả iPhone lẫn Android | **Chọn**. Đã dùng từ đầu dự án |

## Quyết định

- **App:** Flutter.
- **Máy chủ:** Node.js 22 + Express.
- **Kho dữ liệu:** PostgreSQL 16.
- **Cách chạy:** Docker Compose, cả máy lập trình lẫn máy chủ thật.

## Lý do

1. **Tiền nằm một chỗ.** Mọi luật tính tiền, giảm giá, điểm nằm trong máy chủ
   của mình, dễ kiểm tra và dễ viết test.
2. **Sổ sách chính xác.** PostgreSQL giỏi cộng trừ tiền, lập báo cáo ngày và
   giữ dữ liệu không lệch nhau.
3. **Vừa sức.** 120 ly mỗi giờ là nhẹ, một máy chủ nhỏ là đủ.
4. **Không bị trói.** Bộ này phổ biến, miễn phí, chuyển nhà cung cấp máy chủ được.
5. **Mọi máy chạy như nhau** nhờ Docker Compose.

## Được và mất

| Được | Mất |
|---|---|
| Toàn quyền với luật tính tiền và dữ liệu | Tự làm phần đăng nhập bằng mã email (Supabase/Firebase có sẵn) |
| Chi phí dễ đoán: tiền thuê một máy chủ | Tự lo sao lưu dữ liệu, cập nhật bảo mật, theo dõi máy chủ |
| Dễ viết test cho từng luật | Ra bản đầu chậm hơn dùng dịch vụ thuê sẵn |
| Chuyển nhà cung cấp được | Vẫn phải dùng dịch vụ của Apple/Google để báo về điện thoại |

**Ghi chú:** dùng dịch vụ báo của Google (FCM) cho Android **không** có nghĩa
là dùng Firebase làm máy chủ. Đó chỉ là đường chuyển tin, không có lựa chọn khác.
