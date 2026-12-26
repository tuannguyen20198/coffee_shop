# Cơm tấm TÁM TÁM BỒNG — quầy bán hàng

Nhánh Git `com-tam`. App quán cà phê trên `main` không đổi.

## Chạy thử

Quán cơm dùng **database riêng** (`tambong`), không chung với quán cà phê. Làm một lần (ở gốc repo):

```sh
docker compose up -d --wait db
docker compose exec -T db sh -c 'createdb -U "$POSTGRES_USER" tambong'
for f in api/db/schema.sql api/db/migrations/*.up.sql api/db/comtam/thuc-don.sql; do
  docker compose exec -T db sh -c 'psql -U "$POSTGRES_USER" -d tambong -q -v ON_ERROR_STOP=1' < "$f"
done
# Tạo tài khoản chủ quán: thay email của bạn
docker compose exec -T db sh -c 'psql -U "$POSTGRES_USER" -d tambong -c "insert into users (email, role) values ('\''chu@example.com'\'', '\''owner'\'')"'
```

Server (tắt server đang chạy ở cổng 3000 trước). Biến đặt trên dòng lệnh được ưu tiên hơn `api/.env`:

```sh
cd api && DATABASE_URL='postgres://caphego:<mật khẩu>@127.0.0.1:5432/tambong' EMAIL_MODE=file npm run dev
```

App:

```sh
cd app
flutter run -t lib/main_pos.dart -d "iPhone 17 Pro"
flutter run -t lib/main_pos.dart -d emulator-5554 --dart-define-from-file=env/dev.json
```

Mã đăng nhập nằm trong `api/.dev-mailbox/`.

## Bản web (PWA)

```sh
scripts/build-web.sh          # dựng vào api/public/
# rồi chạy server như trên. Khách: http://localhost:3000 · Quầy và quản trị: http://localhost:3000/quan/
```

Server phục vụ luôn app nên app gọi API cùng địa chỉ. **Đăng nhập chỉ chạy trên `localhost` hoặc https** (trình duyệt không cho lưu phiên an toàn qua http), nên điện thoại thật cần server https. Cài lên điện thoại: mở bằng Safari / Chrome → **Thêm vào màn hình chính**. Cần mạng, không bán được khi mất kết nối.

## Đã có (giai đoạn 1)

- Bán hàng: danh mục, lưới món, giỏ; chạm món là thêm; bố cục cho màn rộng và điện thoại.
- Điện thoại (màn hẹp hơn 900): thanh dưới chuyển giữa Bán, Bàn, Online, Bếp, Đơn hàng; các mục còn lại ở nút ⋮. Màn rộng để biểu tượng trên thanh tiêu đề.
- Topping chọn nhiều, có số lượng, miễn phí hoặc tính phí; ghi chú nhanh.
- Tiền mặt: chạm một nút mệnh giá là tạo đơn, hiện tiền thừa; bấm lại không tạo đơn đôi.
- Chuyển khoản: app hiện số phải thu, khách quét QR của quán, người bán thấy tiền vào rồi bấm **Đã nhận tiền**. App **không** tự kiểm với ngân hàng.
- Server tính tiền, mã đơn `TTB-<ngày>-<số>`, lưu vào PostgreSQL.
## Đã có (giai đoạn 2, chủ quán)

- **Doanh thu** (biểu tượng cột): hôm nay, tuần, tháng, năm; số đơn, trung bình mỗi đơn, tiền mặt / chuyển khoản, giờ cao điểm 10:00–12:30, theo giờ, 7 ngày, so với hôm qua, món bán chạy / bán chậm, tỷ trọng từng món, topping. Tự tải lại mỗi 15 giây.
- **Quản lý thực đơn**: thêm nhóm, thêm / sửa món và topping, giá, ảnh (địa chỉ web), ẩn khi hết hàng. Món không xóa hẳn vì đơn cũ còn dùng.
- **Đơn hôm nay**: xem đơn (nhân viên cũng xem được), chủ quán hủy đơn kèm lý do.

## Đã có (giai đoạn 3, một phần)

- **Mã giảm giá**: theo % hoặc số tiền, cả hóa đơn hoặc một món, ngày áp dụng, khung giờ (vd giờ trưa), số lượt, hóa đơn tối thiểu, bật / tắt. Tạo ở Quản lý thực đơn → Giảm giá; lúc bán chạm mã trong giỏ.
- **Nhân viên**: chủ quán cấp và thu quyền theo email ở Quản lý thực đơn → Nhân viên.
- Database `tambong` đã tạo trước đó: chạy thêm `api/db/migrations/005_them_giam_gia_tai_quay.up.sql`.

## Đã có (giai đoạn 4)

Biểu tượng thùng hàng (chủ quán):

- **Kho**: thêm nguyên liệu, nhập (kèm giá), xuất, kiểm kê, lịch sử, báo sắp hết.
- **Định mức**: mỗi món và topping dùng bao nhiêu nguyên liệu. Bán là trừ kho, hủy đơn là trả lại.
- **Chi phí**: điện, nước, thuê, lương, bao bì, mua nguyên liệu, phát sinh.
- **Lợi nhuận**: doanh thu, giá vốn, lợi nhuận gộp, lợi nhuận sau chi phí, nguyên liệu đã dùng.

Cách tính: giá vốn = định mức × giá nhập gần nhất lúc bán. Tiền mua nguyên liệu, bao bì không trừ thêm vào lợi nhuận (đã nằm trong giá vốn). Dòng "Thu trừ tiền thực chi" thì trừ cả tiền mua hàng; khoản đã ghi bằng Nhập kho thì đừng ghi lại ở Chi phí.
- Database `tambong` đã tạo trước đó: chạy thêm `006_them_kho_chi_phi.up.sql`.

## Đã có (giai đoạn 2b)

- **Nhóm món**: đổi tên (biểu tượng bút); xóa nhóm trống (biểu tượng thùng rác, chỉ hiện khi nhóm chưa có món). Nhóm đã có món, kể cả món đang ẩn, thì chuyển món sang nhóm khác trước.
- **Ngày cũ**: Đơn hàng lùi theo ngày; Doanh thu và Lợi nhuận lùi theo ngày, tuần, tháng, năm bằng hai nút ‹ ›.

## Chấm công

⋮ → **Chấm công**. Mỗi người tự bấm **Vào ca** / **Ra ca** trên tài khoản của mình. Chủ quán xem tổng giờ từng người theo ngày, tuần, tháng, và sửa giờ khi ai quên ra ca (có ghi vào Nhật ký). Lượt chưa ra ca không được tính giờ. Chưa tính lương, chưa kiểm vị trí: bấm ở đâu cũng được.

Database `tambong` đã tạo trước đó: chạy thêm `016_them_cham_cong.up.sql`.

## Sổ nợ

- **Ghi nợ:** nút **Ghi nợ** trong giỏ ở quầy, hoặc trong hộp Thu tiền của bàn. Bắt buộc tên và số điện thoại; khách đã nợ thì chạm tên để điền.
- **Thu nợ:** ⋮ → **Sổ nợ** → chọn khách → **Thu nợ**, trả một phần hoặc hết, tiền mặt hoặc chuyển khoản.
- **Tính tiền:** bán nợ tính vào doanh thu ngay ngày bán (dòng **Bán nợ**); thu nợ không tính doanh thu lần nữa. Thu nợ tiền mặt được cộng vào tiền mặt của ca đang mở. Hủy đơn nợ thì trừ nợ; đã trả nhiều hơn số còn lại thì sổ hiện số âm (quán còn giữ của khách).
- Nhân viên ghi và thu nợ được; mọi lần đều vào Nhật ký.
- Đơn online chưa ghi nợ được.

Database `tambong` đã tạo trước đó: chạy thêm `015_them_so_no.up.sql`.

## Chuông báo và tìm đơn

- **Báo ngay (realtime):** quầy giữ kênh WebSocket `/api/v1/pos/live`; việc ghi nào của quầy hay đơn khách đặt thành công thì server gửi tín hiệu, màn Bán / Bàn / Online / Bếp tải lại liền. Tin đầu tiên app gửi là vé đăng nhập (chỉ nhân viên, chủ quán). Đứt thì tự nối lại; vẫn hỏi định kỳ để dự phòng. Server sau proxy phải cho phép WebSocket; chạy nhiều tiến trình thì phải đổi cách báo.
- **Chuông:** reo khi có đơn online mới, và khi màn Bếp có món mới. Bản web phát tiếng (trình duyệt chỉ cho phát sau khi đã chạm vào trang ít nhất một lần); app cài trên iOS / Android chỉ rung. Tắt ở ⋮ → **Tắt chuông báo**; tải lại trang thì bật lại. Không reo khi app / tab đang đóng.
- **Tìm đơn:** ô ở đầu màn Đơn hàng, gõ ít nhất 3 ký tự của mã đơn, số điện thoại hoặc tên khách. Tìm mọi ngày, tối đa 50 đơn mới nhất. Tên phải gõ đúng dấu.

## Gộp bàn, tách hóa đơn

Ở màn một bàn, trên thanh tiêu đề:

- **Tách hóa đơn:** chọn món và số lượng khách này trả → thu tiền. Phần đó thành một đơn riêng đã thu, món còn lại ở lại bàn. Mã giảm giá (nếu chọn) tính trên phần đang trả.
- **Gộp bàn:** chuyển hết món sang một bàn đang có khách; bàn cũ trống. Đơn cũ hiện ở Đơn hàng là "ĐÃ HỦY: Gộp vào …" với 0 đồng.

## Hết món và thứ tự món

- **Báo hết:** ở màn Bán, nhấn giữ món → **Báo hết**. Quầy và trang khách ngừng bán tới hết ngày (giờ Việt Nam), hôm sau tự bán lại. Chạm vào món đang hết để bán lại sớm. Nhân viên làm được, có ghi vào Nhật ký. Ẩn hẳn món thì dùng công tắc ở Quản lý thực đơn.
- **Thứ tự:** Quản lý thực đơn → **Sắp xếp thứ tự** → mũi tên lên / xuống cho nhóm và món. Trang khách theo cùng thứ tự.

- **Số suất mỗi ngày:** Quản lý thực đơn → chạm món → nhập số suất (để trống: không giới hạn). Ô món hiện "còn N"; hết thì hiện **Hết suất**, trang khách ẩn món, quầy, bàn và đơn online đều không nhận thêm. Đơn chưa hủy đều giữ suất; hủy đơn hoặc bỏ món khỏi bàn thì trả lại. Sang ngày mới đếm lại từ đầu. Đơn online đặt hôm nay tính vào suất hôm nay.

Database `tambong` đã tạo trước đó: chạy thêm `013_them_het_mon.up.sql` và `014_them_so_suat.up.sql`.

## Giao tận nơi

Bật ở ⋮ → **Cài đặt** → Giao tận nơi: phí đồng giá mỗi đơn, và mức tiền món (đã trừ giảm giá) được miễn phí. Mặc định tắt.

Khách chọn **Giao tận nơi**, nhập địa chỉ, chọn giờ muốn nhận, trả tiền khi nhận. Server tính phí; tổng đổi giữa lúc xem và lúc đặt thì báo lại. Quán xử lý ở Đơn online: Nhận đơn → Món đã xong → **Đang giao** → Thu tiền mặt / chuyển khoản.

**Theo khu vực:** Cài đặt → Giao tận nơi → **Thêm khu** (tên, phí). Còn khu đang dùng thì khách phải chọn khu và trả phí của khu; ẩn hết khu thì quay lại phí đồng giá. Mức miễn phí giao áp dụng cho cả hai.

Doanh thu gồm cả phí giao (có dòng **Phí giao đã thu**). Chưa có: phân người giao, bản đồ.

Database `tambong` đã tạo trước đó: chạy thêm `012_them_giao_hang.up.sql` và `017_them_khu_giao.up.sql`.

## Nhật ký hoạt động (chủ quán)

Nút ⋮ → **Nhật ký hoạt động**: theo ngày, ai làm gì lúc mấy giờ. Gồm hủy đơn (kèm lý do, đã thu tiền hay chưa), bỏ món khỏi bàn (đã bưng ra hay chưa), đổi giá / tên / ẩn món và topping, mã giảm giá, cấp và thu quyền nhân viên, đổi cài đặt (kể cả ảnh QR).

Hủy đơn và bỏ món xem được cả ngày cũ. Các việc còn lại chỉ ghi từ khi chạy `011_them_nhat_ky.up.sql`. Kho có lịch sử riêng ở màn Kho.

## Cài đặt (chủ quán)

Giờ mở cửa (mặc định 05:00–14:00), nhận đơn online theo giờ / luôn nhận / tạm đóng, và địa chỉ ảnh QR (https) hiện khi bấm Chuyển khoản. Bán tại quầy không bị chặn theo giờ.
Database `tambong` đã tạo trước đó: chạy thêm `007_them_cai_dat_quan.up.sql`.

## Khách đặt món online

Không đăng nhập: chọn món, topping, nhập tên, số điện thoại, giờ lấy (mỗi 15 phút, trong giờ mở cửa), mã giảm giá. Nhận tại quán, trả khi lấy. Tra đơn bằng mã đơn + số điện thoại.
Quán xử lý ở biểu tượng xe máy **Đơn online**: Nhận đơn → Món đã xong → Thu tiền mặt / chuyển khoản, hoặc Từ chối kèm lý do. Doanh thu tính và kho trừ lúc thu tiền.
Chặn đặt ảo: một số điện thoại tối đa 3 đơn chưa lấy trong ngày, giới hạn số lần đặt theo IP. Số điện thoại **không** được xác minh.
Database `tambong` đã tạo trước đó: chạy thêm `008_them_don_online.up.sql`.

## Ăn tại quán (bàn)

Biểu tượng bàn: sơ đồ bàn (có sẵn 10 bàn). Chạm bàn → Gọi món → Gửi món; gọi thêm cộng vào đơn đang mở. Đánh dấu món đã ra, chuyển bàn, thu tiền mặt / chuyển khoản (có mã giảm giá) thì bàn trống lại. Trả trước hay sau đều được, nhưng thu tiền xong là bàn trống.
Chủ quán thêm bàn (+), giữ lâu để đổi tên / ẩn. Món đã ra chỉ chủ quán bỏ được; mọi món bị bỏ đều ghi lại người bỏ (bảng `pos_removed_items`, chưa có màn xem). Doanh thu và kho tính lúc thu tiền.
Database `tambong` đã tạo trước đó: chạy thêm `009_them_ban_an_tai_cho.up.sql`.

## Chốt ca và màn hình bếp (⋮ trên điện thoại)

- **Chốt ca:** mở ca với tiền lẻ đầu ca; cuối ca nhập số đếm được và tiền đã lấy ra (kèm ghi chú). Phải có = đầu ca + bán tiền mặt − hoàn đơn thu từ ca trước − lấy ra. Nhân viên không thấy số phải có trước khi chốt; chủ quán xem 30 ca gần nhất. Không mở ca vẫn bán được.
- **Bếp:** món của bàn, mang về và online chung một danh sách, cũ trước; bấm **Xong** (bàn: tính là đã ra; online: chuyển sang "Món đã xong").
- Database `tambong` đã tạo trước đó: chạy thêm `010_them_ca_va_bep.up.sql`.

## Combo
- ⋮ → Quản lý thực đơn → Thêm món (đặt tên, giá combo) → "Combo: chọn món bên trong".
- Combo bán một giá; kho và số suất trừ theo món bên trong; bếp thấy từng món. Một món bên trong hết thì combo cũng ngừng bán.
- Combo không lồng combo.

## Tích điểm
- Bật ở ⋮ → Cài đặt → Tích điểm (mặc định tắt).
- Mỗi phần cơm (món bật "Phần cơm: mua được 1 điểm") = 1 điểm, theo số điện thoại. Lúc đầu bật sẵn cho các món trong nhóm tên bắt đầu bằng "Cơm".
- Ở quầy hoặc lúc thu tiền bàn: "Khách tích điểm" → nhập số → đủ 10 điểm thì đổi, được giảm bằng giá phần cơm rẻ nhất trong đơn. Phần được tặng không sinh điểm; hủy đơn thì điểm trả lại.
- Đơn online tích điểm khi thu tiền, nhưng chỉ đổi điểm tại quán (số điện thoại đặt online chưa được xác minh). Không đổi điểm khi bán nợ.
- Đơn bán trước khi có tính năng này không được tính điểm.

Database `tambong` đã tạo trước đó: chạy thêm `018_them_combo_tich_diem.up.sql`.

## Khách hàng (chủ quán)
⋮ → Khách hàng: gom theo số điện thoại trên đơn (đặt online, ghi nợ, tích điểm). Xem số đơn, tổng đã mua, nợ, điểm, lần mua gần nhất; lọc theo mới mua / mua nhiều / còn nợ; bấm vào xem tối đa 50 đơn gần nhất. Đơn không ghi số điện thoại thì không tính.

## Phân quyền nhân viên
⋮ → Quản lý thực đơn → Nhân viên → chạm một người → tích quyền → Lưu. Có hiệu lực ngay.
- Nhân viên đang có giữ nguyên việc đã làm được. Nhân viên mới: bán hàng, bàn, đơn online, bếp, chốt ca.
- Chỉ chủ quán: quản lý nhân viên và quyền, nhật ký, sửa giờ công, lịch sử ca.
- Quyền "Cài đặt" gồm cả ảnh QR ngân hàng (nơi khách chuyển tiền tới): chỉ cấp cho người tin cậy.

## Nhật ký trước / sau
Chạm một dòng có mũi tên để xem giá trị trước và sau. Dòng ghi trước đây không có phần này.

Database `tambong` đã tạo trước đó: chạy thêm `019_them_nhat_ky_truoc_sau.up.sql` và `020_them_phan_quyen.up.sql`.

## Đối soát cuối ca và cảnh báo
- Chốt ca thấy: tiền mặt (kèm chênh lệch), chuyển khoản phải vào, bán ghi nợ, thu nợ.
- Chuyển khoản đối chiếu bằng tay: nhập tổng tiền xem trong app ngân hàng lúc chốt, hoặc chủ quán nhập / sửa sau (được ghi vào nhật ký). App chưa nối ngân hàng.
- Đơn chuyển khoản bị hủy ngay trong ca không tính vào số phải vào: ngân hàng sẽ dư, nhớ kiểm đã trả lại khách chưa.
- Màn Doanh thu hiện cảnh báo: nguyên liệu sắp hết, khách còn nợ, ca đang mở.

Database `tambong` đã tạo trước đó: chạy thêm `021_them_doi_soat_ca.up.sql`.

## Nhập hàng và công nợ nhà cung cấp
⋮ → Nhập hàng (cần quyền kho).
- Phiếu nhập: nhà cung cấp (hoặc "Mua lẻ"), ngày, các dòng nguyên liệu, trả đủ hoặc còn nợ. Tồn kho tự cộng, giá nhập được cập nhật.
- Ba cách trả: **tiền trong ngăn kéo** (tự trừ vào tiền của ca, đừng ghi thêm ở "Lấy ra chi việc khác"), tiền mặt ngoài, chuyển khoản.
- Nhập nhầm: chạm vào phiếu để hủy; kho trừ lại, số trả kèm phiếu không còn tính.
- Không còn ghi "Mua nguyên liệu" ở Chi phí (trước đây dễ bị tính hai lần). Khoản đã ghi vẫn giữ. Nút "Nhập" ở màn Kho vẫn còn để chỉnh nhanh, đừng dùng cả hai cho cùng một lần mua.

Database `tambong` đã tạo trước đó: chạy thêm `022_them_nha_cung_cap.up.sql`.

## Giá vốn bình quân và hao hụt
- Giá vốn lấy theo **giá bình quân** của hàng trong kho (mỗi lần nhập tính lại), không lấy giá lần mua cuối. Giá vốn của đơn đã bán giữ nguyên.
- Xuất bỏ và kiểm kê thiếu vào dòng **Hao hụt**, trừ vào lợi nhuận. Kiểm kê dư thì bù lại. Các lần xuất bỏ, kiểm kê trước đây không tính.
- Lần kiểm kê đầu tiên để khai tồn ban đầu cũng được coi là "dư" nếu nguyên liệu đã có giá: khai tồn ban đầu bằng nút **Nhập**, đừng dùng kiểm kê.
- Món đã bưng ra rồi bỏ khỏi bàn chưa được tính vào hao hụt.

Database `tambong` đã tạo trước đó: chạy thêm `023_them_gia_binh_quan.up.sql`.

## Ghi chú khách
⋮ → Khách hàng → chạm một người → biểu tượng bút: đặt tên, ghi chú (vd "không hành"). Tìm được theo ghi chú.
Database `tambong` đã tạo trước đó: chạy thêm `024_them_ghi_chu_khach.up.sql`.

## Chưa có

| Giai đoạn | Việc |
|---|---|
| 3 | VietQR TPBank và đối soát; in hóa đơn và phiếu bếp; hoàn tiền và lịch sử thao tác |
| 4b | Tải ảnh món từ máy |

- **VietQR tự đối soát:** cần tài khoản TPBank hoặc nhà cung cấp VietQR có webhook, và server có địa chỉ https. Chưa có thì người bán xác nhận bằng tay. QR hiện là ảnh cố định, khách tự nhập số tiền.
- Giá cơm sườn bì chả, cơm thập cẩm, canh, nước và các topping ngoài bì là giá gợi ý, cần chủ quán sửa.
- Sao lưu dùng `scripts/backup.sh` (xem `docs/van-hanh.md`).
