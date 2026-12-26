# Tám Tám Bồng — phân tích hiện trạng và kế hoạch giai đoạn tiếp

Lập ngày 26/12/2026, theo mã ở nhánh `com-tam` (commit `8c38981`). Đây là bản đề xuất, chưa sửa mã và chưa đổi database.

## 1. Hệ thống hiện tại

- App Flutter (quầy, trang khách, bản web PWA) → server Node + Express (`routes` → `services` → `repositories`) → PostgreSQL.
- Tiền, giảm giá, điểm do server tính. Nhiều thiết bị dùng chung một server, quầy được báo ngay qua WebSocket.
- Database: migration `004`–`018` chỉ phục vụ quán cơm. Test: server 143, app 177, đều đạt ở lần chạy gần nhất.

## 2. Đối chiếu 12 yêu cầu

| # | Yêu cầu | Hiện có | Còn thiếu |
|---|---|---|---|
| 1, 2, 3 | Không phá, không dữ liệu giả, kiểm trước | Nguyên tắc, xem mục 6 | |
| 4 | Dashboard | Doanh thu, số đơn, trung bình đơn, theo giờ, 7 ngày, món bán chạy / chậm, topping, theo ngày–tuần–tháng–năm | Cảnh báo sắp hết hàng, nợ còn lại, ca đang mở |
| 5 | Đối soát cuối ca | Tiền mặt: đầu ca, bán, trả nợ, hoàn, lấy ra, đếm, chênh lệch | Chuyển khoản và ghi nợ không nằm trong chốt ca |
| 6 | Phân quyền | 2 vai trò: chủ quán, nhân viên | Quyền theo từng chức năng |
| 7 | Nhật ký | Người, giờ, câu mô tả cho: giá, món, mã giảm giá, nhân viên, cài đặt, khu giao, nợ, giờ công, hủy đơn, bỏ món | Dữ liệu trước / sau; nhóm món, định mức, kho, chi phí, bàn chưa được ghi |
| 8 | Kho và định mức | Nguyên liệu, định mức món và topping, tự trừ khi thu tiền, trả lại khi hủy, đánh dấu sắp hết, kiểm kê | Cảnh báo ngoài màn Kho |
| 9 | Nhà cung cấp | Chưa có (chỉ nhập kho kèm giá) | Toàn bộ |
| 10 | Giá vốn, lợi nhuận | Giá vốn theo định mức, chi phí, lãi gộp, lãi ròng, cảnh báo món chưa có định mức | Giá bình quân, hao hụt |
| 11 | Khách hàng | Danh sách, lịch sử mua, nợ, tích điểm | Sửa tên, ghi chú khách |
| 12 | Sao lưu, đồng bộ | `scripts/backup.sh`, `scripts/restore.sh`; đồng bộ qua server chung | Lịch tự động, bản sao ở nơi khác, server ngoài quán |

## 3. Chỗ cần sửa (tìm thấy khi đọc mã)

1. **Tiền mua hàng có thể bị tính hai lần.** Báo cáo cộng cả giá trị nhập kho lẫn khoản chi loại "nguyên liệu / bao bì". Ghi một lần mua ở cả hai chỗ thì "Tiền đã mua hàng" gấp đôi.
2. **Giá vốn dùng giá nhập lần cuối**, không phải giá bình quân. Một lần mua giá cao làm lệch giá vốn của cả hàng cũ còn trong kho.
3. **Hao hụt không vào lợi nhuận.** Xuất bỏ và kiểm kê thiếu chỉ giảm tồn kho, nên lãi cao hơn thực tế.
4. **Món đã làm rồi bỏ khỏi bàn không trừ kho**, vì kho trừ lúc thu tiền.
5. **Định mức chưa nhập** (database thử: 10 nguyên liệu, 0 dòng định mức). Chưa nhập thì không tự trừ kho và giá vốn bằng 0.
6. **Sao lưu chạy tay**, nằm cùng máy với database.

## 4. Đề xuất database

Chỉ thêm bảng và cột. Cột mới trên bảng cũ để trống được hoặc có giá trị mặc định, nên đơn cũ giữ nguyên.

| Migration | Thay đổi |
|---|---|
| `019` nhật ký | `pos_activity`: thêm `entity`, `entity_id`, `before jsonb`, `after jsonb`; mở rộng danh sách `kind` |
| `020` phân quyền | Bảng `pos_permissions(user_id, permission)`, khóa chính cả hai cột. Migration cấp sẵn cho nhân viên hiện có đúng những quyền họ đang dùng |
| `021` chốt ca | `pos_shifts`: thêm `transfer_sales`, `debt_sales`, `debt_repaid_cash`, `debt_repaid_transfer`, `counted_transfer` (để trống được; ca cũ không có số) |
| `022` nhà cung cấp | `pos_suppliers`; `pos_purchases` (phiếu nhập: nhà cung cấp, ngày, tổng, `request_id`, hủy có lý do); `pos_purchase_items`; `pos_supplier_payments`; `stock_moves.purchase_id`. Công nợ tính từ phiếu trừ lần trả, không lưu riêng |
| `023` giá vốn | `ingredients.avg_cost numeric`, khởi đầu bằng `unit_cost`; giá vốn của đơn đã bán không tính lại |
| `024` khách hàng | `pos_customers(phone, name, note)`; số liệu mua vẫn tính từ đơn |

Quyền đề xuất: bán hàng, bàn, đơn online, bếp, bán nợ, thu nợ, hủy đơn, bỏ món đã bưng, chốt ca, xem doanh thu, kho và nhập hàng, thực đơn, khách hàng, cài đặt. Chủ quán luôn đủ quyền. Server kiểm quyền; app chỉ ẩn nút.

## 5. Kế hoạch theo giai đoạn

Làm xong, kiểm, rồi mới sang giai đoạn sau. Mỗi giai đoạn một hoặc hai commit.

| Giai đoạn | Việc | Xong khi |
|---|---|---|
| A | Nhật ký trước / sau (`019`), phân quyền (`020`) | Mỗi thao tác sửa có người, giờ, trước, sau; thiếu quyền thì server trả 403; nhân viên cũ làm được như trước |
| B | Chốt ca đủ 3 loại tiền (`021`), thêm cảnh báo vào Dashboard | Cuối ca thấy tiền mặt, chuyển khoản, ghi nợ, chênh lệch |
| C | Nhà cung cấp, phiếu nhập, công nợ (`022`) | Nhập hàng một chỗ, tồn kho và nợ tự cập nhật, không còn tính tiền mua hai lần |
| D | Giá bình quân, hao hụt trong lợi nhuận (`023`) | Báo cáo lãi có dòng hao hụt; đơn cũ không đổi số |
| E | Ghi chú khách (`024`), sao lưu có lịch và thử khôi phục vào database riêng | Có bản sao tự động và một lần khôi phục thử thành công |
| F | Đưa lên VPS (cần chi phí) | Dùng được ngoài mạng quán, có địa chỉ https |

A làm trước vì B, C, D đều cần ghi nhật ký và kiểm quyền.

## 6. Giữ dữ liệu và chức năng đang chạy

- Sao lưu trước mỗi migration trên database thật. File `.down.sql` xóa dữ liệu của phần mới, chỉ chạy khi đã sao lưu.
- Không xóa, không ghi đè đơn, giá, khách hiện có. Không nạp `seeds` vào database thật (file seed xóa sạch rồi nạp lại).
- Không tạo dữ liệu mẫu trong database thật; test chạy trên database tạm.
- Mỗi giai đoạn chạy toàn bộ test server và app.

Không đề xuất: chế độ bán khi mất mạng (phải đồng bộ ngược và xử lý trùng đơn, việc lớn) và nút khôi phục dữ liệu trong app (bấm nhầm là mất dữ liệu; giữ ở script).

## 7. Cần chủ quán quyết định

1. Database nào là dữ liệu thật? Hiện mới thấy database thử `tambong` trên máy lập trình.
2. Đối soát chuyển khoản: nhập tay tổng tiền xem trong app ngân hàng có được không (chưa nối ngân hàng)?
3. Nhân viên mới mặc định được những quyền nào?
4. Bắt đầu từ giai đoạn A?
