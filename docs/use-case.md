# Use case — CàPhê Go

- **Nguồn:** [docs/dac-ta/nghiep-vu.md](dac-ta/nghiep-vu.md) và sơ đồ [docs/use-case.puml](use-case.puml).
- **Phạm vi:** đúng 15 việc dưới đây (UC15 chuyển từ mục Để sau lên ngày 18/12/2026). Ý tưởng ngoài danh sách ghi ở mục [Để sau](#để-sau).
- **Quy ước:**
  - Chỗ ghi "**cần hỏi chủ quán**" là chưa có thông tin. Khi làm app, không tự đoán.
  - Tiền, giảm giá và điểm luôn do **server tính**. App chỉ hiển thị số server trả về.
  - Việc nào gửi dữ liệu lên server đều có chuyện trục trặc "mất mạng".

## Vai trò

| Vai trò | Tên tiếng Anh | Ghi chú |
|---|---|---|
| Khách | customer | Người đặt món qua app |
| Nhân viên quầy | staff | Việc cụ thể **chưa được xác nhận**: cần hỏi chủ quán |
| Chủ quán | owner | Làm được mọi việc của Nhân viên quầy, cộng thêm việc riêng (theo sơ đồ use case) |
| Thời gian | — | Server tự chạy theo giờ, không có người bấm |

## Luật đã chốt

- Khách **hủy được đơn khi quán chưa pha**.
- Đơn **chuyển khoản** quá **15 phút** chưa trả thì **tự hủy**.
- Khách **tự xóa tài khoản ngay trong app**.
- Khách **đặt lại đơn cũ từ lịch sử đơn**.

## Danh sách

| Mã | Việc | Ai làm |
|---|---|---|
| UC01 | [Đăng nhập](#uc01--đăng-nhập) | Khách |
| UC02 | [Xóa tài khoản](#uc02--xóa-tài-khoản) | Khách |
| UC03 | [Xem thực đơn](#uc03--xem-thực-đơn) | Khách |
| UC04 | [Bỏ vào giỏ](#uc04--bỏ-vào-giỏ) | Khách |
| UC05 | [Đặt đơn mang đi](#uc05--đặt-đơn-mang-đi) | Khách |
| UC06 | [Hủy đơn](#uc06--hủy-đơn) | Khách |
| UC07 | [Theo dõi đơn](#uc07--theo-dõi-đơn) | Khách |
| UC08 | [Đặt lại đơn cũ](#uc08--đặt-lại-đơn-cũ) | Khách |
| UC09 | [Xem điểm](#uc09--xem-điểm) | Khách |
| UC10 | [Nhận đơn](#uc10--nhận-đơn) | Nhân viên quầy, Chủ quán |
| UC11 | [Sửa thực đơn](#uc11--sửa-thực-đơn) | Chủ quán |
| UC12 | [Tạo voucher](#uc12--tạo-voucher) | Cần hỏi chủ quán |
| UC13 | [Xem báo cáo ngày](#uc13--xem-báo-cáo-ngày) | Chủ quán |
| UC14 | [Tự hủy đơn chuyển khoản quá 15 phút](#uc14--tự-hủy-đơn-chuyển-khoản-quá-15-phút) | Thời gian |
| UC15 | [Đánh dấu đơn đang pha / xong](#uc15--đánh-dấu-đơn-đang-pha--xong) | Nhân viên quầy, Chủ quán |

---

## UC01 · Đăng nhập

**Ai làm, cần có gì trước**
- Khách (customer).
- Có một địa chỉ email nhận được thư.
- Nhân viên quầy và Chủ quán đăng nhập cùng cách này ([ADR 0003](adr/0003-dang-nhap.md)).

**Các bước suôn sẻ**
1. Khách nhập email rồi bấm gửi mã.
2. Server gửi **mã 6 số** về email đó.
3. Khách rời app, mở hộp thư, lấy mã rồi quay lại app.
4. Khách nhập mã. Server kiểm tra mã đúng thì cho đăng nhập.
5. App vào màn hình chính ở trạng thái đã đăng nhập.

**Chuyện trục trặc**
- **Email sai định dạng:** app báo ngay, chưa gửi lên server.
- **Mã sai:** server từ chối, app báo "mã không đúng" và cho nhập lại. Cho nhập sai tối đa mấy lần: cần hỏi chủ quán.
- **Mã hết hạn:** server từ chối, app cho gửi lại mã. Mã hết hạn sau bao lâu: cần hỏi chủ quán.
- **Mail tới chậm hoặc không tới:** app có nút gửi lại mã. Phải chờ bao lâu mới được gửi lại: cần hỏi chủ quán.
- **Mất mạng:** khi gửi email hoặc nhập mã mà mất mạng, app báo mất mạng, giữ nguyên chữ đã nhập và cho bấm lại.

**Kiểm tra**
- Khi nhập đúng mã 6 số còn hạn thì vào được app ở trạng thái đã đăng nhập.
- Khi nhập sai mã thì app báo "mã không đúng" và vẫn ở màn nhập mã.
- Khi nhập mã đã hết hạn thì app báo hết hạn và hiện nút gửi lại mã.
- Khi mất mạng lúc bấm gửi mã thì app báo mất mạng và email vừa nhập vẫn còn.

---

## UC02 · Xóa tài khoản

**Ai làm, cần có gì trước**
- Khách (customer).
- Đã đăng nhập.

**Các bước suôn sẻ**
1. Khách vào phần tài khoản, bấm "Xóa tài khoản".
2. App hỏi lại cho chắc, nói rõ việc này không hoàn tác được.
3. Khách xác nhận. App gửi yêu cầu lên server.
4. Server xóa tài khoản. App đăng xuất và về màn đăng nhập.

**Chuyện trục trặc**
- **Khách đổi ý:** bấm hủy ở bước hỏi lại thì không có gì thay đổi.
- **Còn đơn chưa xong** (chưa nhận món): cho xóa ngay, chặn lại hay chờ đơn xong: cần hỏi chủ quán.
- **Điểm và voucher còn lại:** mất hết hay xử lý khác: cần hỏi chủ quán.
- **Mất mạng:** app báo mất mạng, tài khoản vẫn còn và khách vẫn đăng nhập. Khách bấm lại được.

**Kiểm tra**
- Khi xác nhận xóa thì app đăng xuất, và đăng nhập lại bằng email đó không còn thấy dữ liệu cũ.
- Khi bấm hủy ở bước hỏi lại thì tài khoản vẫn còn.
- Khi mất mạng lúc xác nhận xóa thì app báo mất mạng và khách vẫn đăng nhập.

---

## UC03 · Xem thực đơn

**Ai làm, cần có gì trước**
- Khách (customer).
- Không cần đăng nhập ([ADR 0003](adr/0003-dang-nhap.md)); tới lúc đặt đơn (UC05) mới phải đăng nhập.

**Các bước suôn sẻ**
1. Khách mở màn thực đơn.
2. App tải thực đơn từ server: tên món, giá, size **M / L**, mức **đá**, mức **đường**.
3. App hiển thị các món đang bán. Món hết đã bị **tạm ẩn**, không hiện ra.

**Chuyện trục trặc**
- **Mất mạng:** app báo không tải được thực đơn và có nút thử lại. Có hiện thực đơn tải lần trước không: cần hỏi chủ quán.
- **Món vừa bị tạm ẩn khi khách đang xem:** lần tải sau món đó biến mất. Nếu khách vẫn bỏ vào giỏ thì UC05 sẽ chặn.
- **Ngoài giờ mở cửa (6:30 – 21:00):** vẫn cho xem thực đơn hay không: cần hỏi chủ quán.

**Kiểm tra**
- Khi server trả về danh sách món thì app hiện đúng các món đó với giá server trả về.
- Khi một món bị tạm ẩn thì món đó không có trong thực đơn.
- Khi mất mạng thì app báo không tải được và có nút thử lại.

---

## UC04 · Bỏ vào giỏ

**Ai làm, cần có gì trước**
- Khách (customer).
- Đang xem thực đơn (UC03).

**Các bước suôn sẻ**
1. Khách chọn một món.
2. Khách chọn size M / L, mức đá, mức đường và số lượng.
3. Khách bấm bỏ vào giỏ. Món nằm trong giỏ trên máy, chưa gửi lên server.
4. Giỏ hiện số món đã chọn.

**Chuyện trục trặc**
- **Chưa chọn đủ** size, đá, đường: app nhắc chọn trước khi bỏ vào giỏ. Mỗi món có mức mặc định không: cần hỏi chủ quán.
- **Món hết sau khi đã nằm trong giỏ:** giỏ chưa biết. Khi đặt đơn (UC05) server sẽ báo.
- **Giá:** app không tự tính thành tiền hay tổng tiền. Giá M/L, đá và đường có tính thêm tiền không: cần hỏi chủ quán. Tổng tiền lấy từ server ở UC05.
- Việc này không gửi dữ liệu lên server nên không có trục trặc mất mạng.

**Kiểm tra**
- Khi chọn đủ size, đá, đường rồi bấm bỏ vào giỏ thì giỏ có thêm đúng món đó với lựa chọn đó.
- Khi chưa chọn size thì không bỏ được vào giỏ và app nhắc chọn size.
- Khi bỏ cùng một món hai lần với lựa chọn khác nhau thì giỏ có hai dòng riêng.

---

## UC05 · Đặt đơn mang đi

**Ai làm, cần có gì trước**
- Khách (customer).
- Đã đăng nhập (UC01).
- Giỏ có ít nhất một món (UC04).

**Các bước suôn sẻ**
1. Khách mở giỏ, bấm "Đặt trước".
2. Khách chọn **giờ lấy** trong khoảng **6:30 – 21:00**.
3. Khách chọn dùng voucher và/hoặc điểm (nếu có).
4. Khách chọn cách trả: **tiền mặt tại quầy** hoặc **chuyển khoản VietQR**.
5. App gửi lên server: các món, lựa chọn, giờ lấy, voucher, điểm, cách trả, kèm **một mã yêu cầu duy nhất** cho lần đặt này.
6. Server kiểm tra món còn bán và giờ lấy hợp lệ, rồi **tính tiền, giảm giá, điểm**.
7. Server tạo đơn và trả về **mã đơn**, tổng tiền và trạng thái.
8. App hiện mã đơn và số tiền server trả về. Giỏ được làm trống.
9. Nếu chọn VietQR: app hiện mã VietQR. Khách mở app ngân hàng, chuyển khoản rồi quay lại app. Đơn phải trả trong **15 phút** (xem UC14).
10. Khách tới quầy đúng giờ lấy và đưa mã đơn (UC10).

**Chuyện trục trặc**
- **Món vừa hết:** món trong giỏ đã bị tạm ẩn trước khi khách bấm đặt.
  - Server từ chối cả đơn và báo món nào đã hết. Server không tạo đơn thiếu món.
  - App chỉ rõ món hết trong giỏ để khách bỏ ra rồi đặt lại.
  - Có gợi ý món thay thế không: cần hỏi chủ quán.
- **Chọn giờ ngoài 6:30 – 21:00:**
  - App không cho chọn giờ ngoài khoảng này.
  - Server cũng kiểm tra lại và từ chối nếu giờ lấy ngoài khoảng, vì app có thể là bản cũ hoặc đồng hồ máy sai.
  - Giờ lấy sớm nhất là sau mấy phút kể từ lúc đặt: cần hỏi chủ quán.
  - Đặt lúc gần 21:00 hoặc sau giờ đóng cửa cho giờ lấy hôm sau được không: cần hỏi chủ quán.
- **Khung giờ cao điểm 7:00 – 8:30 bị đầy:** có giới hạn số đơn mỗi khung giờ không: cần hỏi chủ quán.
- **Mất mạng rồi bấm lại — chỉ ra một đơn:**
  - App gửi đơn đi, mạng rớt trước khi nhận được trả lời. App không biết server đã tạo đơn hay chưa.
  - App báo mất mạng và cho bấm lại, giữ nguyên giỏ và **giữ nguyên mã yêu cầu** của lần đặt này.
  - Khi khách bấm lại, server thấy mã yêu cầu đã có đơn thì trả về **đúng đơn cũ**, không tạo đơn thứ hai.
  - Khách bấm nút "Đặt trước" nhiều lần liên tiếp: app khóa nút trong lúc chờ server trả lời.
  - Chỉ tạo mã yêu cầu mới khi khách sửa giỏ, giờ lấy, voucher, điểm hoặc cách trả.
- **Voucher không dùng được** (hết hạn, đã dùng, không đủ điều kiện): server báo lý do, app cho bỏ voucher rồi đặt tiếp. Luật voucher: cần hỏi chủ quán.
- **Voucher và điểm cùng lúc:** có cộng được với nhau không: cần hỏi chủ quán.
- **Điểm không đủ:** server báo, app cho bỏ dùng điểm rồi đặt tiếp. Luật điểm: cần hỏi chủ quán.
- **Giá thay đổi** so với lúc bỏ vào giỏ: app hiện tổng tiền server trả về. Có hỏi lại khách trước khi tạo đơn không: cần hỏi chủ quán.
- **VietQR chưa trả trong 15 phút:** đơn tự hủy (UC14).
- **Khách không tới lấy hoặc tới trễ:** cần hỏi chủ quán.
- **Mã đơn là số hay QR:** cần hỏi chủ quán.

**Kiểm tra**
- Khi đặt đơn hợp lệ thì server trả về một mã đơn, app hiện mã đơn và tổng tiền đúng như server trả về, và giỏ trống.
- Khi một món trong giỏ vừa hết thì không có đơn nào được tạo, và app chỉ ra đúng món đã hết.
- Khi chọn giờ lấy 6:00 hoặc 21:30 thì app không cho chọn.
- Khi gửi thẳng lên server giờ lấy ngoài 6:30 – 21:00 thì server từ chối và không tạo đơn.
- Khi mất mạng sau lúc gửi rồi bấm lại hai lần thì server chỉ có **một** đơn, và app hiện đúng mã đơn đó.
- Khi gửi hai lần cùng một mã yêu cầu thì hai lần trả về cùng một mã đơn.
- Khi bấm nhanh nút "Đặt trước" nhiều lần thì chỉ một yêu cầu được gửi đi.
- Khi voucher đã hết hạn thì server báo lý do và không tạo đơn.
- Khi chọn VietQR thì app hiện mã VietQR và thời gian còn lại để trả.
- Khi đặt thành công thì app không tự tính số tiền: số hiện ra trùng số server trả về.

---

## UC06 · Hủy đơn

**Ai làm, cần có gì trước**
- Khách (customer).
- Đã đăng nhập, có đơn chưa nhận món.
- **Quán chưa pha đơn đó** (luật đã chốt).
- Nhân viên quầy hoặc Chủ quán đánh dấu đơn "đang pha" ở [UC15](#uc15--đánh-dấu-đơn-đang-pha--xong).

**Các bước suôn sẻ**
1. Khách mở đơn, bấm "Hủy đơn".
2. App hỏi lại cho chắc.
3. Khách xác nhận. App gửi yêu cầu hủy lên server.
4. Server kiểm tra đơn chưa pha rồi đổi trạng thái thành đã hủy.
5. App hiện đơn đã hủy.

**Chuyện trục trặc**
- **Quán vừa bắt đầu pha:** server từ chối, app báo "quán đã bắt đầu pha, không hủy được nữa".
- **Đơn đã trả VietQR:** hoàn tiền thế nào, mất bao lâu: cần hỏi chủ quán.
- **Đã dùng voucher hoặc điểm:** có trả lại không: cần hỏi chủ quán.
- **Mất mạng:** app báo mất mạng, đơn vẫn như cũ. Khách bấm lại được. Server hủy hai lần cùng một đơn thì kết quả vẫn là một đơn đã hủy.

**Kiểm tra**
- Khi đơn chưa pha mà khách xác nhận hủy thì đơn chuyển sang đã hủy.
- Khi đơn đã đang pha thì server từ chối hủy và app báo lý do.
- Khi mất mạng lúc bấm hủy thì app báo mất mạng, và bấm lại không gây lỗi.

---

## UC07 · Theo dõi đơn

**Ai làm, cần có gì trước**
- Khách (customer).
- Đã đăng nhập, có ít nhất một đơn.

**Các bước suôn sẻ**
1. Khách mở đơn của mình.
2. App tải từ server trạng thái đơn, giờ lấy, mã đơn, tổng tiền và cách trả.
3. App hiện trạng thái hiện tại. Mở app là thấy trạng thái và mã đơn, không phải chờ thông báo.

**Chuyện trục trặc**
- **Mất mạng:** app báo mất mạng. Có hiện trạng thái và mã đơn của lần tải trước không: cần hỏi chủ quán.
- **Các trạng thái đơn** (ví dụ đã đặt, đang pha, xong, đã nhận, đã hủy): danh sách chính xác cần hỏi chủ quán.
- **Mã đơn là số hay QR:** cần hỏi chủ quán.
- **Khách tắt thông báo:** vẫn xem được trạng thái khi mở app.

**Kiểm tra**
- Khi mở đơn thì app hiện đúng trạng thái và mã đơn server trả về.
- Khi đơn bị tự hủy (UC14) thì lần mở sau app hiện đơn đã hủy.
- Khi mất mạng thì app báo mất mạng và có nút thử lại.

---

## UC08 · Đặt lại đơn cũ

**Ai làm, cần có gì trước**
- Khách (customer).
- Đã đăng nhập, có đơn cũ trong **lịch sử đơn** (luật đã chốt).

**Các bước suôn sẻ**
1. Khách mở lịch sử đơn, chọn một đơn cũ.
2. Khách bấm "Đặt lại".
3. App bỏ các món của đơn cũ vào giỏ, giữ size, đá, đường và số lượng.
4. Khách đi tiếp các bước của UC05: chọn giờ lấy, voucher, điểm, cách trả rồi đặt.

**Chuyện trục trặc**
- **Món cũ đã hết hoặc đã bỏ khỏi thực đơn:** app báo món đó không còn bán và không bỏ vào giỏ. Các món còn lại vẫn vào giỏ.
- **Giá đã đổi:** tổng tiền mới do server tính ở UC05, không lấy giá của đơn cũ.
- **Voucher của đơn cũ:** không tự dùng lại. Khách chọn lại ở UC05.
- **Mất mạng:** không tải được lịch sử đơn thì app báo mất mạng. Mất mạng lúc đặt thì xử lý như UC05.
- Lịch sử đơn lưu bao lâu: cần hỏi chủ quán.

**Kiểm tra**
- Khi bấm "Đặt lại" một đơn cũ thì giỏ có đúng các món, size, đá, đường và số lượng của đơn đó.
- Khi một món của đơn cũ đã hết thì món đó không vào giỏ và app báo tên món.
- Khi đặt lại xong thì giá trên đơn mới là giá server trả về lúc đặt.

---

## UC09 · Xem điểm

**Ai làm, cần có gì trước**
- Khách (customer).
- Đã đăng nhập.

**Các bước suôn sẻ**
1. Khách mở phần điểm.
2. App tải số điểm hiện có từ server.
3. App hiện số điểm server trả về.

**Chuyện trục trặc**
- **Mất mạng:** app báo mất mạng và có nút thử lại.
- **Luật điểm** (mỗi đơn được bao nhiêu điểm, bao nhiêu điểm đổi một ly, điểm có hết hạn không): cần hỏi chủ quán.
- Có hiện lịch sử cộng/trừ điểm không: cần hỏi chủ quán.
- App không tự cộng hay trừ điểm, chỉ hiện số của server.

**Kiểm tra**
- Khi mở phần điểm thì app hiện đúng số điểm server trả về.
- Khi một đơn dùng điểm được tạo thì lần mở sau app hiện số điểm mới server trả về.
- Khi mất mạng thì app báo mất mạng và có nút thử lại.

---

## UC10 · Nhận đơn

**Ai làm, cần có gì trước**
- Nhân viên quầy (staff). Chủ quán (owner) cũng làm được.
- Việc cụ thể của nhân viên quầy **chưa được xác nhận**: cần hỏi chủ quán.
- Khách tới quầy và đưa mã đơn.

**Các bước suôn sẻ**
1. Khách đưa mã đơn.
2. Nhân viên nhập hoặc quét mã đơn. Mã là số hay QR: cần hỏi chủ quán.
3. App tải đơn từ server: các món, lựa chọn, tổng tiền, cách trả, đã trả chưa.
4. Nếu trả tiền mặt: nhân viên thu đúng số server trả về.
5. Nhân viên giao món và bấm xác nhận đã giao. App gửi lên server.
6. Server đổi đơn thành đã nhận.

**Chuyện trục trặc**
- **Mã sai hoặc không có:** app báo không tìm thấy đơn.
- **Đơn đã hủy** (khách hủy hoặc tự hủy ở UC14): app báo đơn đã hủy, không giao món.
- **Đơn đã nhận rồi:** app báo đơn đã giao trước đó.
- **VietQR chưa trả:** app báo chưa trả. Quán xác nhận đã nhận tiền bằng cách nào (nhân viên xem hay tự động): cần hỏi chủ quán.
- **Tiền mặt:** có ghi vào app là đã thu không: cần hỏi chủ quán.
- **Khách tới trước hoặc sau giờ lấy:** cần hỏi chủ quán.
- **Mất mạng:** không tải được đơn hoặc không gửi được xác nhận thì app báo mất mạng. Bấm lại xác nhận nhiều lần thì server vẫn chỉ ghi một lần đã nhận. Quầy làm gì khi mất mạng lâu: cần hỏi chủ quán.

**Kiểm tra**
- Khi nhập đúng mã của đơn đã đặt thì app hiện đúng món và tổng tiền server trả về.
- Khi nhập mã của đơn đã hủy thì app báo đơn đã hủy.
- Khi xác nhận đã giao thì đơn chuyển sang đã nhận, và nhập lại mã đó thì app báo đã giao trước đó.
- Khi mất mạng lúc xác nhận rồi bấm lại thì đơn chỉ được ghi đã nhận một lần.

---

## UC11 · Sửa thực đơn

**Ai làm, cần có gì trước**
- Chủ quán (owner).
- Đã đăng nhập bằng tài khoản chủ quán.

**Các bước suôn sẻ**
1. Chủ quán mở phần quản lý thực đơn.
2. Chủ quán thêm món, sửa tên, sửa giá theo size, hoặc **tạm ẩn** món hết.
3. Chủ quán bấm lưu. App gửi lên server.
4. Server lưu lại. Khách thấy thực đơn mới ở lần tải sau (UC03).

**Chuyện trục trặc**
- **Ai bấm "tạm ẩn" món hết** (nhân viên quầy hay chủ quán): cần hỏi chủ quán.
- **Đổi giá khi đã có đơn chờ chứa món đó:** đơn đã đặt giữ giá cũ hay theo giá mới: cần hỏi chủ quán.
- **Xóa hẳn món** hay chỉ ẩn: cần hỏi chủ quán.
- **Thiếu thông tin** (chưa có tên, chưa có giá): app nhắc điền trước khi lưu. Server cũng kiểm tra lại.
- **Mất mạng:** app báo mất mạng, giữ nguyên chỗ đã sửa và cho bấm lưu lại.

**Kiểm tra**
- Khi chủ quán tạm ẩn một món thì món đó không còn trong thực đơn của khách.
- Khi chủ quán sửa giá thì thực đơn của khách hiện giá mới ở lần tải sau.
- Khi tài khoản khách gọi việc sửa thực đơn thì server từ chối.
- Khi mất mạng lúc lưu thì app báo mất mạng và chỗ đã sửa vẫn còn.

---

## UC12 · Tạo voucher

**Ai làm, cần có gì trước**
- **Chưa có ai được giao:** cần hỏi chủ quán.
- Toàn bộ luật voucher (giảm bao nhiêu, hạn dùng, mỗi khách dùng mấy lần, đơn tối thiểu, có cộng với điểm không): cần hỏi chủ quán.

**Các bước suôn sẻ**
1. Người được giao mở phần voucher, bấm tạo mới.
2. Người đó nhập thông tin voucher theo luật quán chốt (cần hỏi chủ quán).
3. Bấm lưu. App gửi lên server.
4. Server lưu voucher. Khách dùng được voucher này ở UC05.

**Chuyện trục trặc**
- **Trùng mã voucher:** server từ chối, app báo mã đã có.
- **Thông tin không hợp lệ** (ví dụ ngày hết hạn trước ngày bắt đầu): server từ chối và báo lý do.
- **Người không có quyền tạo:** server từ chối.
- **Mất mạng:** app báo mất mạng, giữ nguyên thông tin đã nhập và cho bấm lại. Bấm lại không tạo hai voucher.

**Kiểm tra**
- Khi người có quyền tạo voucher hợp lệ thì khách dùng được voucher đó khi đặt đơn.
- Khi tạo voucher trùng mã thì server từ chối.
- Khi tài khoản khách gọi việc tạo voucher thì server từ chối.
- Khi mất mạng lúc lưu rồi bấm lại thì chỉ có một voucher được tạo.

---

## UC13 · Xem báo cáo ngày

**Ai làm, cần có gì trước**
- Chủ quán (owner).
- Đã đăng nhập bằng tài khoản chủ quán.

**Các bước suôn sẻ**
1. Chủ quán mở báo cáo ngày.
2. Chủ quán chọn ngày (mặc định hôm nay).
3. App tải báo cáo từ server.
4. App hiện các con số server trả về.

**Chuyện trục trặc**
- **Báo cáo gồm những số nào:** cần hỏi chủ quán. Các số đề xuất ở mục 5 của [nghiep-vu.md](dac-ta/nghiep-vu.md).
- **Ngày chưa có đơn:** app hiện báo cáo trống, không báo lỗi.
- **Mất mạng:** app báo mất mạng và có nút thử lại.
- Mọi con số do server tính, app không tự cộng.

**Kiểm tra**
- Khi chủ quán mở báo cáo một ngày thì app hiện đúng các số server trả về cho ngày đó.
- Khi ngày đó chưa có đơn thì app hiện báo cáo trống.
- Khi tài khoản khách hoặc nhân viên gọi báo cáo ngày thì server từ chối.
- Khi mất mạng thì app báo mất mạng và có nút thử lại.

---

## UC14 · Tự hủy đơn chuyển khoản quá 15 phút

**Ai làm, cần có gì trước**
- Thời gian: server tự chạy, không có người bấm.
- Có đơn chọn **chuyển khoản VietQR** mà chưa được xác nhận đã trả.

**Các bước suôn sẻ**
1. Server đếm 15 phút từ lúc tạo đơn.
2. Hết 15 phút mà đơn vẫn chưa trả, server đổi đơn thành đã hủy (luật đã chốt).
3. Lần sau khách mở đơn (UC07) thì thấy đơn đã hủy. Nhân viên nhập mã đơn (UC10) cũng thấy đơn đã hủy.

**Chuyện trục trặc**
- **Quán biết đã nhận tiền bằng cách nào** (tự động hay nhân viên xem): cần hỏi chủ quán.
- **Tiền tới sát hoặc ngay sau phút thứ 15:** giữ đơn hay hủy và hoàn tiền: cần hỏi chủ quán.
- **Đơn dùng voucher hoặc điểm bị tự hủy:** có trả lại không: cần hỏi chủ quán.
- **Có báo cho khách khi đơn bị tự hủy không:** cần hỏi chủ quán.
- **Đơn tiền mặt:** không bị tự hủy theo luật này.
- **Server khởi động lại:** đơn quá 15 phút vẫn phải bị hủy khi server chạy lại.

**Kiểm tra**
- Khi đơn VietQR quá 15 phút chưa trả thì đơn chuyển sang đã hủy.
- Khi đơn VietQR đã trả trước 15 phút thì đơn không bị hủy.
- Khi đơn trả tiền mặt quá 15 phút thì đơn không bị hủy.
- Khi đơn đã bị tự hủy thì khách mở đơn thấy đã hủy, và nhân viên không giao món được.

---

## UC15 · Đánh dấu đơn đang pha / xong

**Ai làm, cần có gì trước**
- Nhân viên quầy (staff). Chủ quán (owner) cũng làm được.
- Đơn đang ở trạng thái đã đặt hoặc đang pha.
- Chuyển từ mục "Để sau" lên ngày 18/12/2026, vì UC06 cần trạng thái "đang pha".

**Các bước suôn sẻ**
1. Nhân viên mở đơn (nhập hoặc quét mã đơn, như UC10).
2. Nhân viên bắt đầu pha, bấm "Đang pha". App gửi lên server; server đổi đơn sang đang pha. Từ lúc này khách không hủy được nữa (UC06).
3. Pha xong, nhân viên bấm "Xong". Server đổi đơn sang xong.
4. Khách mở đơn (UC07) thấy trạng thái mới.

**Chuyện trục trặc**
- **Đơn VietQR chưa trả:** server không cho chuyển sang đang pha, app báo "đơn chưa trả tiền". Cách quán biết đã nhận tiền: cần hỏi chủ quán.
- **Đơn vừa bị khách hủy hoặc tự hủy (UC14):** server từ chối, app báo đơn đã hủy.
- **Bấm sai thứ tự** (ví dụ đơn đã xong mà bấm "Đang pha"): server từ chối, không cho đi lùi.
- **Mất mạng:** app báo mất mạng, đơn vẫn như cũ. Bấm lại cùng một nút thì server vẫn chỉ đổi một lần.
- Có báo cho khách khi đơn xong không: thông báo đẩy còn ở mục "Để sau".

**Kiểm tra**
- Khi nhân viên bấm "Đang pha" ở đơn đã đặt thì đơn sang đang pha, và khách bấm hủy bị từ chối.
- Khi nhân viên bấm "Xong" ở đơn đang pha thì đơn sang xong.
- Khi bấm "Đang pha" ở đơn VietQR chưa trả thì server từ chối.
- Khi bấm "Đang pha" ở đơn đã xong hoặc đã hủy thì server từ chối.
- Khi tài khoản khách gọi việc này thì server từ chối.

---

## Để sau

Các ý dưới đây nằm ngoài 15 việc. Chưa làm.

- Đổi điểm lấy ly (luật điểm: cần hỏi chủ quán).
- Thông báo đẩy khi đơn đổi trạng thái.
- Xử lý khách không tới lấy hoặc tới trễ.
- Nhắc cập nhật app, và chỉ bắt buộc cập nhật khi bản cũ không dùng được nữa.
- Xác nhận đã nhận tiền VietQR (tự động hay nhân viên xem).
