# Màn hình app CàPhê Go

- **Nguồn:** [docs/use-case.md](../use-case.md) (UC01–UC14) và [nghiep-vu.md](nghiep-vu.md).
- **Phạm vi:** 12 màn. Chỉ liệt kê nội dung, chưa vẽ giao diện, chưa viết code.
- **Quy ước:**
  - **[ĐOÁN]**: use case và đặc tả không nói, tôi tự đoán. Cần người dùng hoặc chủ quán xác nhận.
  - **(server)**: số do server tính và trả về. App chỉ hiển thị, không tự tính (tiền, giảm giá, điểm).
  - "Cần hỏi chủ quán": chưa có thông tin, giữ nguyên như trong use case.

## Tóm tắt

| # | Màn | Phục vụ việc | Ai thấy |
|---|---|---|---|
| 1 | Màn chào | Không có use case riêng [ĐOÁN]; dẫn tới UC01, UC03 | Khách |
| 2 | Đăng nhập | UC01 | Khách |
| 3 | Trang chủ | UC03 | Khách |
| 4 | Chi tiết món | UC04 | Khách |
| 5 | Giỏ hàng | UC04, UC05 (bắt đầu), UC08 (đích đến) | Khách |
| 6 | Thanh toán | UC05 | Khách |
| 7 | Theo dõi đơn | UC07, UC06, UC14 (thấy kết quả) | Khách |
| 8 | Lịch sử | UC08, UC07 (mở lại đơn) | Khách |
| 9 | Điểm | UC09 | Khách |
| 10 | Thông báo | Không có use case [ĐOÁN]; thông báo đẩy đang ở mục "Để sau" | Khách |
| 11 | Hồ sơ | UC02 | Khách |
| 12 | Quản lý của quán | UC10, UC11, UC12, UC13 | Nhân viên quầy, Chủ quán |

---

## 1. Màn chào

**Phục vụ việc:** không có use case riêng [ĐOÁN]. Là màn đầu tiên, dẫn khách sang Đăng nhập (UC01) hoặc Trang chủ (UC03).

**Chữ và số trên màn**
- Tên quán: CàPhê Go.
- Giờ mở cửa: 6:30 – 21:00.
- Dòng "Chỉ bán mang đi — đặt trước, tới quầy lấy" [ĐOÁN].
- Hiện màn này mỗi lần mở app hay chỉ lần đầu [ĐOÁN].

**Nút bấm chính**
- "Đăng nhập" → màn 2.
- "Xem thực đơn" → màn 3 [ĐOÁN]: phải đăng nhập mới xem được thực đơn không là chỗ cần hỏi chủ quán (UC03).

---

## 2. Đăng nhập

**Phục vụ việc:** UC01 Đăng nhập.

**Chữ và số trên màn**
- Bước 1: ô nhập **email**.
- Bước 2: dòng "Đã gửi mã tới <email>", ô nhập **mã 6 số**.
- Thông báo lỗi: "Email không đúng định dạng", "Mã không đúng", "Mã đã hết hạn", "Mất mạng, thử lại".
- Mã hết hạn sau bao lâu: cần hỏi chủ quán. Có hiện đồng hồ đếm ngược trên màn không [ĐOÁN].
- Nhân viên và chủ quán dùng chung màn này hay màn khác: cần hỏi chủ quán.

**Nút bấm chính**
- "Gửi mã" (bước 1).
- "Xác nhận" (bước 2).
- "Gửi lại mã" (bước 2). Phải chờ bao lâu mới bấm được: cần hỏi chủ quán.
- "Đổi email" để quay về bước 1 [ĐOÁN].

---

## 3. Trang chủ

**Phục vụ việc:** UC03 Xem thực đơn.

**Chữ và số trên màn**
- Giờ mở cửa 6:30 – 21:00. Banner của app hiện tại đang ghi sai 7:00 – 22:00 (xem nghiep-vu.md, mục "Chỗ còn thiếu").
- Lưới món, mỗi món có: **tên món**, **giá** (server). Hiện giá size M hay "từ … đ" [ĐOÁN].
- Ảnh món [ĐOÁN]: đặc tả chưa nói món có ảnh.
- Món hết đã bị tạm ẩn, không hiện ra.
- Số món trong giỏ, hiện trên nút giỏ.
- Khi mất mạng: dòng "Không tải được thực đơn".
- Lối vào đơn đang chờ, nếu có [ĐOÁN].
- Nhóm món (cà phê, trà…) [ĐOÁN]: đặc tả chưa có.

**Nút bấm chính**
- Chạm vào một món → màn 4.
- Nút giỏ → màn 5.
- "Thử lại" khi mất mạng.
- Thanh điều hướng tới Lịch sử, Điểm, Thông báo, Hồ sơ [ĐOÁN].

---

## 4. Chi tiết món

**Phục vụ việc:** UC04 Bỏ vào giỏ.

**Chữ và số trên màn**
- **Tên món**.
- **Size M / L**, kèm **giá** từng size (server). Giá M/L: cần hỏi chủ quán.
- **Mức đá**, **mức đường**. Có những mức nào (ví dụ 0 / 50 / 100%) [ĐOÁN]; có tính thêm tiền không: cần hỏi chủ quán.
- **Số lượng**.
- Mô tả món [ĐOÁN].
- Màn này không hiện thành tiền do app tự tính.

**Nút bấm chính**
- Chọn size, chọn đá, chọn đường.
- "−" / "+" số lượng.
- "Bỏ vào giỏ". Khi chưa chọn đủ size, đá, đường thì app nhắc chọn. Có mức mặc định không: cần hỏi chủ quán.

---

## 5. Giỏ hàng

**Phục vụ việc:** UC04 Bỏ vào giỏ (xem và sửa giỏ); UC05 Đặt đơn mang đi (bước bắt đầu); UC08 Đặt lại đơn cũ (món của đơn cũ được bỏ vào đây).

**Chữ và số trên màn**
- Mỗi dòng: **tên món**, **size**, **đá**, **đường**, **số lượng**.
- Giá từng dòng và tổng tiền: chỉ hiện khi server đã tính [ĐOÁN]. App không tự cộng. Nếu server chưa trả số thì ghi "Tổng tiền tính khi đặt".
- Dấu "Đã hết" trên dòng có món vừa hết (server báo ở UC05).
- Dòng "Món … không còn bán" khi đặt lại đơn cũ (UC08).
- Giỏ trống: dòng "Giỏ chưa có món".

**Nút bấm chính**
- "−" / "+" số lượng từng dòng.
- "Xóa" một dòng.
- "Đặt trước" → màn 6.

---

## 6. Thanh toán

**Phục vụ việc:** UC05 Đặt đơn mang đi.

**Chữ và số trên màn**
- Tóm tắt món: tên, size, đá, đường, số lượng.
- **Giờ lấy**: chỉ chọn được trong 6:30 – 21:00. Giờ sớm nhất và khung giờ cao điểm bị đầy: cần hỏi chủ quán.
- **Voucher**: mã đang dùng; dòng lỗi khi voucher không dùng được (server báo lý do).
- **Điểm**: số điểm hiện có và số điểm dùng cho đơn này (server). Voucher có dùng cùng điểm được không: cần hỏi chủ quán.
- **Cách trả**: tiền mặt tại quầy / chuyển khoản VietQR.
- **Tạm tính, giảm giá, tổng tiền** (server). Server có tính trước khi khách bấm đặt không, hay chỉ sau khi tạo đơn [ĐOÁN]: nếu chỉ tính sau thì phần này chỉ hiện sau khi đặt.
- Sau khi đặt thành công:
  - **Mã đơn**.
  - **Tổng tiền** (server).
  - Nếu chọn VietQR: **mã VietQR** và **thời gian còn lại** trong 15 phút. Hiện ở màn này hay chuyển sang màn 7 [ĐOÁN].
- Lỗi: "Món … vừa hết", "Giờ lấy không hợp lệ", "Mất mạng, bấm lại để thử" (bấm lại vẫn chỉ ra một đơn).

**Nút bấm chính**
- Chọn giờ lấy.
- Nhập / bỏ voucher.
- Bật / tắt dùng điểm.
- Chọn tiền mặt / VietQR.
- "Đặt trước": bị khóa trong lúc chờ server trả lời.
- Sau khi đặt: "Mở app ngân hàng" (VietQR) [ĐOÁN], "Xem đơn" → màn 7.

---

## 7. Theo dõi đơn

**Phục vụ việc:** UC07 Theo dõi đơn; UC06 Hủy đơn; UC14 (khách thấy đơn đã tự hủy).

**Chữ và số trên màn**
- **Mã đơn**: số hay QR, có phải xem được khi mất mạng không: cần hỏi chủ quán.
- **Trạng thái đơn**. Danh sách trạng thái: cần hỏi chủ quán. Ví dụ: đã đặt, đang pha, xong, đã nhận, đã hủy [ĐOÁN].
- **Giờ lấy**.
- Món: tên, size, đá, đường, số lượng.
- **Tổng tiền**, giảm giá, điểm đã dùng (server).
- **Cách trả** và **đã trả chưa**.
- Đơn VietQR chưa trả: **thời gian còn lại** trong 15 phút, và mã VietQR để trả tiếp [ĐOÁN].
- Đơn tự hủy: dòng "Đơn đã hủy vì quá 15 phút chưa chuyển khoản" [ĐOÁN].
- Khi mất mạng: dòng "Mất mạng". Có hiện trạng thái lần tải trước không: cần hỏi chủ quán.

**Nút bấm chính**
- "Hủy đơn": chỉ hiện khi quán chưa pha. Bấm thì app hỏi lại cho chắc.
- "Tải lại" [ĐOÁN]: cập nhật trạng thái bằng tay hay tự cập nhật, chưa chốt.

---

## 8. Lịch sử

**Phục vụ việc:** UC08 Đặt lại đơn cũ; UC07 (mở lại một đơn).

**Chữ và số trên màn**
- Danh sách đơn, mỗi đơn có: **ngày giờ đặt**, **mã đơn**, tóm tắt món, **tổng tiền** (server), **trạng thái**.
- Lịch sử lưu bao lâu: cần hỏi chủ quán.
- Chưa có đơn: dòng "Chưa có đơn nào".

**Nút bấm chính**
- Chạm một đơn → màn 7.
- "Đặt lại" → bỏ món vào giỏ (màn 5).

---

## 9. Điểm

**Phục vụ việc:** UC09 Xem điểm.

**Chữ và số trên màn**
- **Số điểm hiện có** (server).
- Cách tính điểm, bao nhiêu điểm đổi một ly: cần hỏi chủ quán.
- Lịch sử cộng / trừ điểm: cần hỏi chủ quán.
- Khi mất mạng: dòng "Mất mạng".

**Nút bấm chính**
- "Thử lại" khi mất mạng.
- "Đổi ly" chưa có: việc đổi điểm lấy ly đang ở mục "Để sau" của use case.

---

## 10. Thông báo

**Phục vụ việc:** không có use case. Thông báo đẩy đang ở mục "Để sau" của use case. Cả màn là [ĐOÁN]: cần người dùng xác nhận có làm màn này ở bản đầu không.

**Chữ và số trên màn** [ĐOÁN]
- Danh sách tin, mỗi tin có: **giờ**, **nội dung** (ví dụ "Đơn #… đã xong", "Đơn #… đã hủy vì quá 15 phút"), **mã đơn**.
- Tin khuyến mãi / voucher mới [ĐOÁN].
- Chưa có tin: dòng "Chưa có thông báo".

**Nút bấm chính** [ĐOÁN]
- Chạm một tin về đơn → màn 7.

---

## 11. Hồ sơ

**Phục vụ việc:** UC02 Xóa tài khoản.

**Chữ và số trên màn**
- **Email** đang đăng nhập.
- Tên khách hoặc số điện thoại [ĐOÁN]: đặc tả chỉ có email.
- Khi bấm xóa: lời hỏi lại, nói rõ không hoàn tác được. Điểm, voucher còn lại và đơn chưa xong xử lý ra sao: cần hỏi chủ quán.

**Nút bấm chính**
- "Xóa tài khoản".
- "Đăng xuất" [ĐOÁN]: không có trong 14 việc, nhưng hay đi kèm đăng nhập.

---

## 12. Quản lý của quán

**Phục vụ việc:** UC10 Nhận đơn; UC11 Sửa thực đơn; UC12 Tạo voucher; UC13 Xem báo cáo ngày.

**Ai thấy:**
- Nhân viên quầy: phần Nhận đơn. Việc của nhân viên chưa được xác nhận: cần hỏi chủ quán.
- Chủ quán: tất cả các phần.
- Phần Tạo voucher: chưa có ai được giao, cần hỏi chủ quán.
- Một màn chia nhiều phần, hay mỗi phần một màn riêng [ĐOÁN].
- Nằm trong cùng app với khách hay app riêng [ĐOÁN].

**Chữ và số trên màn**
- **Nhận đơn (UC10):**
  - Ô nhập / quét **mã đơn**.
  - Đơn tìm được: món, size, đá, đường, số lượng; **tổng tiền** (server); **cách trả**; **đã trả chưa**; **giờ lấy**.
  - Lỗi: "Không tìm thấy đơn", "Đơn đã hủy", "Đơn đã giao trước đó", "Chưa chuyển khoản".
  - Danh sách đơn sắp tới giờ lấy [ĐOÁN].
- **Sửa thực đơn (UC11):**
  - Danh sách món: **tên**, **giá M / L**, trạng thái **đang bán / tạm ẩn**.
  - Ô sửa tên, giá từng size.
- **Tạo voucher (UC12):**
  - Ô nhập **mã voucher**. Các ô còn lại (giảm bao nhiêu, hạn dùng, điều kiện): cần hỏi chủ quán.
- **Báo cáo ngày (UC13):**
  - **Ngày** đang xem.
  - Các con số (server). Báo cáo gồm số nào: cần hỏi chủ quán. Số đề xuất ở mục 5 của [nghiep-vu.md](nghiep-vu.md): số đơn, doanh thu, số ly 7:00 – 8:30, tỷ lệ tiền mặt / VietQR…

**Nút bấm chính**
- Nhận đơn: "Tìm đơn" / "Quét mã" [ĐOÁN], "Đã giao".
- Sửa thực đơn: "Thêm món", "Lưu", "Tạm ẩn" / "Bán lại". Ai bấm tạm ẩn: cần hỏi chủ quán.
- Tạo voucher: "Tạo voucher".
- Báo cáo ngày: chọn ngày.

---

## Use case nào nằm ở màn nào

| Use case | Màn |
|---|---|
| UC01 Đăng nhập | 2 |
| UC02 Xóa tài khoản | 11 |
| UC03 Xem thực đơn | 3 |
| UC04 Bỏ vào giỏ | 4, 5 |
| UC05 Đặt đơn mang đi | 5, 6 |
| UC06 Hủy đơn | 7 |
| UC07 Theo dõi đơn | 7, 8 |
| UC08 Đặt lại đơn cũ | 8, 5 |
| UC09 Xem điểm | 9 |
| UC10 Nhận đơn | 12 |
| UC11 Sửa thực đơn | 12 |
| UC12 Tạo voucher | 12 |
| UC13 Xem báo cáo ngày | 12 |
| UC14 Tự hủy đơn chuyển khoản quá 15 phút | Không có màn riêng (server tự làm); thấy kết quả ở 7 và 12 |

**Lệch với app hiện tại** (chưa sửa): app mới có `menu_screen.dart` (gần với màn 3) và `cart_screen.dart` (gần với màn 5). App đang tự tính thành tiền, trái với quy ước "(server)" ở trên.
