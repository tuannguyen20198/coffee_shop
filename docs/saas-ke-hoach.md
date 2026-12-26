# Kế hoạch chuyển sang SaaS nhiều quán

Ngày 26/12/2026. Làm trên nhánh `saas`. **Giai đoạn 0 đến 5 đã xong**, các giai đoạn sau chưa làm.

## 1. Hiện trạng

Chuyển được, không phải viết lại. Nhưng hiện cả hệ thống giả định **chỉ có một quán**.

- Node + Express + PostgreSQL, khoảng 100 route. Mọi truy vấn đi qua một file (`api/src/repositories/db.js`), nên có một chỗ để gắn "đang làm cho quán nào".
- Trước giai đoạn 1 có 36 bảng, **không bảng nào có `shop_id`**. Một phần là của app cà phê (`orders`, `vouchers`, `point_history`, `devices`, `notifications`…); `categories`, `products`, `toppings` dùng chung cho cả hai.
- Giao diện web/PWA đã có quầy, quản trị và trang khách đặt món.

Chỗ sẽ lộ hoặc trộn dữ liệu nếu thêm quán thứ hai:

| Chỗ | Vấn đề |
|---|---|
| Cài đặt (`pos_settings`) | Chỉ một dòng: giờ mở cửa, QR ngân hàng, phí giao dùng chung |
| Ca làm (`pos_shifts`) | Cả hệ thống chỉ mở được một ca |
| Tên topping, nguyên liệu, bàn, khu giao, nhà cung cấp, mã giảm giá | Phải khác nhau trên toàn hệ thống |
| Khách (`pos_customers`, tích điểm, sổ nợ) | Nhận theo số điện thoại, hai quán sẽ chung điểm và công nợ |
| Tài khoản (`users.role`) | Vai trò gắn vào người, không gắn vào quán |
| Báo tin tức thời (`posHub`) | Gửi tín hiệu cho mọi quầy đang nối |
| Kết nối database | Database chạy thử dùng tài khoản superuser: **Row Level Security sẽ bị bỏ qua** |

## 2. Thiết kế

### Bảng mới

| Bảng | Nội dung |
|---|---|
| `shops` | tên, `slug` (đường dẫn), địa chỉ, điện thoại, logo, màu, trạng thái (mở / khóa) |
| `shop_members` | `shop_id`, `user_id`, vai trò `owner` / `staff` |
| `plans` | FREE / PRO / BUSINESS, giá, danh sách tính năng — Super Admin sửa |
| `subscriptions` | quán, gói, hết hạn, các lần thu tiền |
| `support_grants` | chủ quán cho phép hỗ trợ: phạm vi, hạn |
| `support_requests`, `announcements` | yêu cầu hỗ trợ, thông báo |

Super Admin là cờ riêng trên `users`. Khách đặt món không phải thành viên quán.

### Tách dữ liệu: bốn lớp

1. Mọi bảng nghiệp vụ có `shop_id NOT NULL`; ràng buộc duy nhất đổi thành "duy nhất trong một quán".
2. Khóa ngoại ghép `(shop_id, id)`: đơn của quán A không trỏ được tới món của quán B (RLS không chặn việc này).
3. Row Level Security (`FORCE`), server nối bằng tài khoản **không** phải superuser, đặt `app.shop_id` trong từng giao dịch.
4. Server tự xác định quán: trang khách theo `slug`; nhân viên theo `shop_members`. Quán được chọn luôn đối chiếu với tư cách thành viên, không tin `shop_id` máy khách gửi.

Kiểm chứng: bộ test tạo **hai quán**, gọi mọi route bằng tài khoản quán này vào dữ liệu quán kia; tất cả phải bị từ chối. Route mới chưa có trong bộ test thì test đỏ.

## 3. Các giai đoạn

| GĐ | Việc | Xong khi |
|---|---|---|
| 0 | Nhánh `saas` tách từ `com-tam`; sao lưu; chốt các câu ở mục 4 | Quán vẫn bán được bằng `com-tam` |
| 1 | `shops`, thêm `shop_id`, gán dữ liệu cũ cho quán số 1 (Tám Tám Bồng) | Số dòng trước và sau bằng nhau; test cũ đạt |
| 2 | Tách dữ liệu: bốn lớp ở trên, báo tin theo quán | Test hai quán đạt |
| 3 | `shop_members`, đăng ký quán, menu mẫu, cài đặt, logo, màu | Đăng ký quán mới và bán được ngay |
| 4 | Giao diện: trang giới thiệu, đăng ký, `/shop/<slug>`, PWA theo quán | Khách hai quán thấy hai thực đơn khác nhau |
| 5 | Super Admin: quán, khóa/mở, người dùng, gói, gia hạn, hỗ trợ, thông báo, doanh thu phần mềm | Khóa quán thì quầy và trang đặt món của quán đó ngừng |
| 6 | Chặn tính năng theo gói ở server; xuất Excel | Gói FREE gọi API PRO bị từ chối |
| 7 | Đưa lên máy chủ: tên miền, https, gửi email, sao lưu ra ngoài máy, khôi phục riêng một quán | Quán ngoài mạng nhà dùng được |
| 8 | Nhiều chi nhánh (BUSINESS); đối soát ngân hàng tự động (PRO) | Làm khi có quán cần |

Mỗi giai đoạn: migration có up và down, chạy thử trên **bản sao** database trước, test đạt rồi mới làm tiếp.

Giai đoạn 1–6 làm và thử được trên máy. Giai đoạn 7 cần tiền thuê máy chủ và tên miền. Đối soát tự động cần thêm nhà cung cấp có webhook.

### Giai đoạn 1 đã làm gì

- Migration `025_them_quan`: bảng `shops`, cột `shop_id` cho 26 bảng nghiệp vụ, dữ liệu cũ thuộc quán 1. 10 bảng tài khoản và app cà phê giữ nguyên.
- "Duy nhất" (tên, mã đơn, ca đang mở, cài đặt, số điện thoại khách…) thành duy nhất trong một quán.
- `shop_id` mặc định lấy từ `app.shop_id`, chưa đặt thì là 1. **Chưa tách dữ liệu**: chưa được tạo quán thứ hai cho tới khi xong giai đoạn 2.
- `api/tests/shops.test.js`: bảng mới quên `shop_id` thì test đỏ.

Database `tambong` đang có thì chạy thêm `025_them_quan.up.sql` (thử trên bản sao trước).

### Giai đoạn 2 đã làm gì

- Migration `026_tach_du_lieu_quan`: bảng `shop_members` (chủ quán, nhân viên theo từng quán; chuyển từ `users.role`, cột này không còn quyết định quyền), khóa ngoại ghép `(shop_id, id)`, Row Level Security.
- Mỗi request đổi sang vai database `caphego_app` và đặt `app.shop_id`. Không dùng `FORCE`: tài khoản chủ bảng vẫn thấy hết để chạy migration và sao lưu; server luôn đổi vai trước khi đọc ghi.
- Chọn quán bằng header `X-Shop: <slug>` (kênh quầy: `?shop=<slug>`). Không nêu: nhân viên chỉ thuộc một quán thì là quán đó, còn lại là quán 1.
- Route của app cà phê tắt, bật lại bằng `CAFE_ROUTES=on`.
- `api/tests/isolation.test.js`: hai quán gọi chéo mọi route của quầy. **Thêm route mới thì thêm vào bảng trong file này.**
- `scripts/restore.sh` cấp lại quyền cho `caphego_app` (`api/db/grants.sql`).

Đặt chủ quán cho một quán (chạy bằng tài khoản chủ database):

```sql
INSERT INTO shop_members (shop_id, user_id, role)
SELECT 1, id, 'owner' FROM users WHERE lower(email) = lower('email-chu-quan@...')
ON CONFLICT (shop_id, user_id) DO UPDATE SET role = 'owner';
```

Còn lại: app và web chưa gửi `X-Shop` (giai đoạn 4); người thuộc nhiều quán chưa chọn được quán; khóa quán chưa có tác dụng (giai đoạn 5); giới hạn số lần thử tính chung cho mọi quán.

### Giai đoạn 3 đã làm gì

- Migration `027_them_dang_ky_quan`: `shops` thêm tên chủ quán, gói (quán 1 là BUSINESS); RLS để quán chỉ sửa được hồ sơ của mình.
- `POST /api/v1/shops` (đã đăng nhập bằng mã email): `shop_name`, `owner_name`, `phone`, `address`, `slug` và `plan` không bắt buộc. Tạo quán, chủ quán, menu mẫu (4 món, 3 topping) và 5 bàn trong một giao dịch.
- `GET/PUT /api/v1/pos/admin/shop`: tên, địa chỉ, điện thoại, logo (địa chỉ https), màu. `GET /api/v1/shop/info`: phần công khai.

Còn lại: **chưa có màn hình** đăng ký và hồ sơ quán, chưa có tải ảnh logo từ máy (giai đoạn 4). Mỗi tài khoản tạm thời một quán. Gói mới chỉ được ghi lại, chưa chặn tính năng (giai đoạn 6).

### Giai đoạn 4 đã làm gì

- `/` là trang giới thiệu (`api/src/pages/home.html`); `/shop/<slug>` là trang đặt món mang tên, màu, manifest PWA của quán; `/quan/` là quầy và quản trị.
- App quầy: đăng nhập mà chưa thuộc quán nào thì vào màn **Mở quán**; ⋮ → **Hồ sơ quán** có đường dẫn gửi khách, tên, địa chỉ, logo, màu.
- Trang khách gửi `X-Shop`, nhớ đơn riêng theo từng quán. Tự đăng ký chỉ được gói miễn phí.

Còn lại: logo dán bằng địa chỉ ảnh (chưa tải từ máy); biểu tượng khi cài PWA dùng chung; màu riêng mới áp cho trang khách, chưa áp cho quầy.

### Giai đoạn 5 đã làm gì

- Migration `028_them_quan_tri_nen_tang`: cờ `users.is_super_admin`, khóa tài khoản, `shops.paid_until`, bảng `plans`, `subscription_payments`, `support_requests`, `announcements`, `platform_log`.
- App: ⋮ → **Quản trị nền tảng** (chỉ Super Admin): tổng quan, quán (khóa, mở, gia hạn), tài khoản, giá gói, hỗ trợ, thông báo. ⋮ → **Gói và hỗ trợ** cho quán.
- Khóa quán: quầy và trang đặt món của quán ngừng; vẫn gửi hỗ trợ được.
- Giá gói PRO, BUSINESS để trống cho tới khi Super Admin đặt. Thu tiền bằng chuyển khoản, ghi nhận tay.

Bật Super Admin (bằng tài khoản chủ database):

```sql
UPDATE users SET is_super_admin = true WHERE lower(email) = lower('email@...');
```

Còn lại: Super Admin **không** xem được dữ liệu bán hàng của quán (chưa làm quyền hỗ trợ tạm thời `support_grants`); thông báo chỉ hiện trong màn Gói và hỗ trợ; hết hạn gói chưa chặn gì (giai đoạn 6); nhật ký quản trị xem qua API `/admin/log`, chưa có trong màn hình.

### Mã QR gọi món

`/shop/<slug>/qr` là trang in mã QR của quán (`/qr.png` là ảnh); app hiện mã ở ⋮ → Hồ sơ quán. Dùng gói `qrcode` ở server. Mã ghi địa chỉ đang mở trang, hoặc `PUBLIC_URL` nếu có đặt — trên máy chủ thật **phải đặt** biến này. Mã của quán mở trang đặt món nhận tại quán; gọi món theo bàn dùng mã riêng (dưới đây).

### Gọi món theo bàn (migration 029)

- Mỗi bàn có mã QR riêng chứa chuỗi bí mật (`/shop/<slug>?ban=<mã>`). Chủ quán in tất cả từ nút QR ở màn Bàn (đường dẫn in hết hạn sau 15 phút); lộ mã thì bấm **Đổi mã** rồi in lại bàn đó.
- Khách chọn món, bấm **Gọi món**. Yêu cầu nằm chờ ở màn Bàn (có chuông); nhân viên bấm **Nhận** thì mới vào đơn bàn và báo bếp, bấm từ chối thì bỏ.
- Giá do server tính. Mỗi bàn tối đa 5 yêu cầu đang chờ; gửi lại cùng `request_id` không tạo trùng.
- Gọi tại bàn vẫn chạy khi quán tắt đặt online.

## 4. Đã chốt (26/12/2026, theo đề xuất)

| Câu hỏi | Chốt |
|---|---|
| Đăng nhập bằng mật khẩu (như yêu cầu) hay giữ mã gửi email (đang dùng)? | Giữ mã email: đỡ phải làm quên mật khẩu, đỡ lộ mật khẩu. Đổi thì phải sửa ADR 0003 |
| App cà phê (dùng chung server và vài bảng) xử lý sao? | Tắt các route cà phê ở bản SaaS, giữ nguyên ở `main`. Để mở thì lộ thực đơn các quán |
| Quán đầu tiên ở gói nào? | BUSINESS, để không mất chức năng đang dùng (kho, giá vốn) |
| Làm chi nhánh ngay từ đầu? | Chưa. Làm sau tốn công sửa báo cáo và kho, nhưng giờ chưa có quán nào cần |
| Thu phí phần mềm bằng cách nào? | Chuyển khoản, Super Admin ghi nhận tay |

## 5. Rủi ro

- Giai đoạn 1–2 chạm gần như mọi câu SQL. Đây là phần lớn nhất và dễ sót nhất.
- Giữ dữ liệu khách của nhiều quán là trách nhiệm pháp lý (bảo vệ dữ liệu cá nhân). Trước khi mời quán ngoài cần điều khoản và chính sách riêng tư; nên hỏi người rành luật.
- Một máy chủ hỏng là mọi quán cùng ngừng bán; hiện chưa có chế độ bán khi mất mạng.
- Chưa bán thử thật ngày nào. Nên dùng ở quán mình một thời gian trước khi mời quán khác.
