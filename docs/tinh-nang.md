# Tính năng đã làm và chưa làm

Cập nhật 26/12/2026, nhánh `saas`. Chi tiết: [com-tam.md](com-tam.md) (bán hàng), [saas-ke-hoach.md](saas-ke-hoach.md) (nhiều quán), [van-hanh.md](van-hanh.md) (vận hành).

Hệ thống mới chạy trên máy phát triển, **chưa đưa lên máy chủ và chưa bán thật ngày nào**.

## Đã làm

### Bán hàng
- Bán tại quầy: topping, ghi chú món, tiền mặt, chuyển khoản (người bán tự xác nhận), ghi nợ.
- Bàn ăn tại chỗ: gọi món, chuyển bàn, gộp bàn, tách hóa đơn.
- Màn bếp; chuông và cập nhật tức thời khi có đơn mới.
- Đơn online: nhận đơn, báo trạng thái, giao tận nơi theo khu vực.
- Danh sách đơn, tìm đơn, hủy đơn.

### Thực đơn và khách
- Món, nhóm món, topping, combo, báo hết món, giới hạn số suất mỗi ngày.
- Mã giảm giá; tích điểm (đủ 10 phần tặng 1).
- Danh sách khách theo số điện thoại, tên và ghi chú khách; sổ nợ.

### Quản lý quán
- Nhân viên, phân quyền chi tiết, chấm công.
- Mở và chốt ca, đối soát tiền mặt và chuyển khoản.
- Doanh thu, cảnh báo; lợi nhuận.
- Kho, định mức, giá vốn bình quân, hao hụt.
- Nhà cung cấp, phiếu nhập, công nợ nhà cung cấp.
- Nhật ký hoạt động (trước và sau khi sửa); cài đặt quán.

### Nhiều quán
- Dữ liệu từng quán tách riêng, chặn ngay ở database.
- Tự đăng ký quán, menu mẫu, hồ sơ quán (tên, logo, màu).
- Trang giới thiệu; trang gọi món riêng `/shop/<tên-quán>`; mã QR của quán.
- Super Admin: quán, khóa và mở, tài khoản, giá gói, gia hạn, tiền gói đã thu, hỗ trợ, thông báo.

### Nền tảng và an toàn
- Web cài được lên màn hình chính (PWA); app iOS chạy trên máy ảo.
- Đăng nhập bằng mã gửi email.
- Sao lưu hằng ngày 14:30 có khôi phục thử. Lịch này đang sao lưu database `tambong`, **không phải** `tambong_saas` mà server nhánh `saas` đang dùng.

## Chưa làm

| Việc | Ghi chú |
|---|---|
| Chặn tính năng theo gói FREE / PRO / BUSINESS | Giai đoạn 6. Hiện gói nào cũng dùng được mọi thứ |
| Xuất Excel | Giai đoạn 6 |
| Đưa lên máy chủ, tên miền, https | Giai đoạn 7, cần tiền thuê |
| Nhiều chi nhánh | Giai đoạn 8 |
| Đối soát chuyển khoản tự động | Cần nhà cung cấp VietQR có webhook và máy chủ https |
| Gọi món theo bàn bằng QR | Mã hiện tại chỉ đặt nhận tại quán |
| Super Admin xem dữ liệu quán khi được chủ quán cho phép | Hiện không xem được |
| Tải logo, ảnh món từ máy | Logo dán bằng địa chỉ ảnh |
| Một tài khoản nhiều quán | Mỗi email một quán |
| Bán khi mất mạng | |
| In hóa đơn, phiếu bếp | Bạn đã bỏ qua |
| Hiện ghi chú khách lúc bán; hỏi "đã nấu chưa?" khi bỏ món; tích điểm đơn ghi nợ | Việc nhỏ |
| Điều khoản và chính sách riêng tư | Cần trước khi mời quán ngoài |

## Việc bạn cần làm

1. Bán thử một ngày; nhiều màn mới chỉ qua test tự động, chưa được xem bằng mắt.
2. Nhập công thức món và tồn kho đầu, nếu không giá vốn chưa đúng.
3. Sửa các giá đang là giá gợi ý (cơm sườn bì chả, cơm thập cẩm, canh, nước, topping).
4. Đặt giá gói PRO, BUSINESS trong Quản trị nền tảng.
5. Quét thử mã QR bằng điện thoại cùng Wi-Fi.
