# Sơ đồ dữ liệu (ERD) — CàPhê Go

Tài liệu này mô tả **sổ sách của quán** (cơ sở dữ liệu PostgreSQL) gồm những
bảng nào, mỗi bảng ghi gì và các bảng nối với nhau ra sao. Chưa có code SQL.

- **Nguồn:** [docs/use-case.md](use-case.md) (UC01–UC14), [docs/dac-ta/man-hinh.md](dac-ta/man-hinh.md),
  [docs/kien-truc.md](kien-truc.md), [ADR 0002](adr/0002-chon-cong-nghe.md).
- **Phạm vi:** đúng **12 bảng**. Không có bảng giỏ hàng: giỏ nằm trên điện thoại
  của khách, chỉ gửi lên server khi đặt đơn (UC04, UC05).
- **Quy ước ghi chú:**
  - **[ĐOÁN]**: tài liệu nguồn không nói, tôi tự đề xuất. Cần người dùng hoặc chủ quán xác nhận.
  - "Cần hỏi chủ quán": chưa có luật, cột để sẵn chỗ nhưng chưa chốt cách dùng.

## Cách đọc tài liệu này

| Từ | Nghĩa đời thường |
|---|---|
| **Bảng** (table) | Một cuốn sổ, ví dụ sổ khách, sổ đơn hàng. |
| **Dòng** (row) | Một trang trong sổ: một khách, một đơn. |
| **Cột** (column) | Một ô cần điền trên mỗi trang: email, giờ lấy, tổng tiền. |
| **Khóa chính** (primary key, PK) | Số riêng của từng dòng, không dòng nào trùng. Giống số thứ tự trang. |
| **Khóa ngoại** (foreign key, FK) | Ô ghi số riêng của một dòng ở **bảng khác**, để trỏ sang đó. Ví dụ đơn hàng ghi "của khách số 12". |
| **Duy nhất** (unique) | Không hai dòng nào được ghi giống nhau ở ô này, ví dụ hai tài khoản không trùng email. |
| **Một–nhiều** (one-to-many, 1–n) | Một dòng bên này ứng với nhiều dòng bên kia. Một khách có nhiều đơn, mỗi đơn chỉ của một khách. |
| **Nhiều–nhiều** (many-to-many, n–n) | Nhiều dòng bên này ứng với nhiều dòng bên kia. Một đơn có nhiều món, một món nằm trong nhiều đơn. Luôn cần một bảng ở giữa để ghi từng cặp. |
| **Có thể để trống** (nullable) | Ô được phép bỏ trống, ví dụ đơn không dùng voucher. |

## Quy ước chung cho mọi bảng

- **Tên bảng** viết tiếng Anh, số nhiều (`users`, `orders`). Tên cột tiếng Anh.
- **Khóa chính** của mọi bảng là cột `id`: số tự tăng (bigint identity) [ĐOÁN].
- **Tiền** lưu bằng **số nguyên đồng** (integer), không có phần lẻ. Ví dụ 29.000đ ghi là `29000`.
  Mọi số tiền do server tính rồi mới ghi vào sổ; app chỉ đọc ra.
- **Giờ** lưu **kèm múi giờ** (timestamptz), nên không bao giờ nhầm giờ máy chủ với giờ Việt Nam.
  Kiểm tra giờ mở cửa 6:30 – 21:00 và cắt "một ngày" cho báo cáo (UC13) đều theo giờ Việt Nam (Asia/Ho_Chi_Minh).
- **Điểm** lưu bằng số nguyên.
- Hầu hết bảng có `created_at` (lúc tạo dòng). Bảng hay sửa có thêm `updated_at` (lúc sửa gần nhất).
- **Lưu lại lúc bán** (snapshot): tên món, giá, tùy chọn và mã voucher được **chép vào đơn** ngay lúc đặt.
  Sau này chủ quán đổi giá hay đổi tên món thì hóa đơn cũ không đổi theo. Xem mục [Lưu lại lúc bán](#lưu-lại-lúc-bán).

## Sơ đồ

Ký hiệu ở hai đầu đường nối: `||` là đúng một, `|o` là không hoặc một, `o{` là không hoặc nhiều.
Sơ đồ chỉ ghi các cột chính; đủ cột xem ở từng bảng bên dưới.

```mermaid
erDiagram
    users ||--o{ refresh_tokens : "giữ đăng nhập"
    users ||--o{ devices : "có điện thoại"
    users ||--o{ orders : "đặt đơn"
    users |o--o{ orders : "nhân viên giao món"
    users |o--o{ vouchers : "tạo voucher"
    users ||--o{ point_history : "cộng trừ điểm"
    users ||--o{ notifications : "nhận tin"
    categories ||--o{ products : "gồm món"
    products ||--o{ product_options : "có tùy chọn"
    products |o--o{ order_items : "được bán trong"
    orders ||--|{ order_items : "gồm dòng món"
    vouchers |o--o{ orders : "được dùng ở"
    orders |o--o{ point_history : "sinh điểm"
    orders |o--o{ notifications : "được báo"

    users {
        bigint id PK
        text email UK "để trống khi xóa tài khoản"
        text role "customer, staff, owner"
        timestamptz deleted_at
    }
    otp_codes {
        bigint id PK
        text email "không nối với users"
        text code_hash
        timestamptz expires_at
        int attempt_count
        timestamptz used_at
    }
    refresh_tokens {
        bigint id PK
        bigint user_id FK
        text token_hash UK
        timestamptz expires_at
        timestamptz revoked_at
    }
    categories {
        bigint id PK
        text name
        int sort_order
    }
    products {
        bigint id PK
        bigint category_id FK
        text name
        int base_price "đồng"
        boolean is_hidden
    }
    product_options {
        bigint id PK
        bigint product_id FK
        text option_group "size, ice, sugar"
        text name
        int price_delta "đồng"
    }
    orders {
        bigint id PK
        text order_code UK
        bigint user_id FK
        text request_id "duy nhất theo khách"
        text status
        timestamptz pickup_at
        text payment_method "cash, vietqr"
        timestamptz paid_at
        bigint voucher_id FK
        text voucher_code "chép lúc bán"
        int total "đồng"
        bigint picked_up_by FK
    }
    order_items {
        bigint id PK
        bigint order_id FK
        bigint product_id FK
        text product_name "chép lúc bán"
        jsonb options "chép lúc bán"
        int unit_price "đồng, chép lúc bán"
        int quantity
        int line_total "đồng"
    }
    vouchers {
        bigint id PK
        text code UK
        int discount_value
        timestamptz starts_at
        timestamptz ends_at
        bigint created_by FK
    }
    point_history {
        bigint id PK
        bigint user_id FK
        bigint order_id FK
        int points_change
        int balance_after
        text reason
    }
    devices {
        bigint id PK
        bigint user_id FK
        text platform "ios, android"
        text push_token UK
    }
    notifications {
        bigint id PK
        bigint user_id FK
        bigint order_id FK
        text title
        timestamptz sent_at
        timestamptz read_at
    }
```

`otp_codes` đứng riêng, không có đường nối nào. Đó là chủ ý: xem [bảng 2](#2-otp_codes--mã-đăng-nhập-gửi-qua-email).

---

## 12 bảng

### 1. `users` — người dùng

Mỗi dòng là một người dùng app: khách, nhân viên quầy hoặc chủ quán.

| Cột | Nghĩa | Kiểu | Khóa / ghi chú |
|---|---|---|---|
| `id` | Số riêng của người dùng | số | **Khóa chính** |
| `email` | Email dùng để đăng nhập | chữ | Duy nhất. Để trống khi tài khoản đã xóa [ĐOÁN] |
| `role` | Vai trò: `customer` (khách), `staff` (nhân viên quầy), `owner` (chủ quán) | chữ | Server dựa vào đây để cho hay chặn việc (UC11, UC13) |
| `created_at` | Lúc tạo tài khoản | giờ kèm múi giờ | |
| `deleted_at` | Lúc khách xóa tài khoản (UC02) | giờ kèm múi giờ | Trống = tài khoản còn dùng |

- **Không có cột "số điểm hiện có".** Số điểm lấy từ dòng mới nhất của `point_history`, để chỉ có một nơi ghi điểm và không bao giờ lệch.
- **Xóa tài khoản (UC02)** [ĐOÁN]: không xóa hẳn dòng, vì đơn cũ vẫn cần cho báo cáo doanh thu. Server ghi `deleted_at`, xóa trắng `email`, xóa vé đăng nhập và điện thoại của người đó. Khách đăng nhập lại bằng email cũ sẽ thành một tài khoản **mới**, không thấy dữ liệu cũ, đúng yêu cầu của UC02. Điểm, voucher và đơn chưa xong xử lý ra sao: cần hỏi chủ quán.
- Nhân viên và chủ quán đăng nhập bằng mã email như khách ([ADR 0003](adr/0003-dang-nhap.md)); server phân quyền theo `role`.

**Trỏ sang bảng khác:** không có. Các bảng khác trỏ vào bảng này.

### 2. `otp_codes` — mã đăng nhập gửi qua email

Mỗi dòng là một mã 6 số đã gửi tới một email (UC01).

| Cột | Nghĩa | Kiểu | Khóa / ghi chú |
|---|---|---|---|
| `id` | Số riêng của lần gửi mã | số | **Khóa chính** |
| `email` | Email nhận mã | chữ | **Không** phải khóa ngoại |
| `code_hash` | Mã 6 số đã được **xáo thành chuỗi không đọc ngược được** (hash) | chữ | Không lưu mã gốc, để người xem được sổ cũng không đăng nhập hộ được |
| `expires_at` | Lúc mã hết hạn | giờ kèm múi giờ | Hết hạn sau bao lâu: cần hỏi chủ quán |
| `attempt_count` | Số lần đã nhập sai | số | Cho sai tối đa mấy lần: cần hỏi chủ quán |
| `used_at` | Lúc mã được dùng thành công | giờ kèm múi giờ | Trống = chưa dùng. Dùng rồi thì không dùng lại được |
| `created_at` | Lúc gửi mã | giờ kèm múi giờ | Dùng để chặn bấm "gửi lại mã" quá dày |

- **Không nối với `users`**: khách mới nhập email lần đầu thì chưa có tài khoản, nên mã chỉ gắn với **email**. Khi khách nhập đúng mã, server mới tìm tài khoản theo email, hoặc tạo tài khoản mới nếu chưa có.

**Trỏ sang bảng khác:** không có.

### 3. `refresh_tokens` — vé giữ đăng nhập

Mỗi dòng là một "vé" giúp một điện thoại giữ trạng thái đăng nhập mà không phải nhập mã lại mỗi lần mở app.

| Cột | Nghĩa | Kiểu | Khóa / ghi chú |
|---|---|---|---|
| `id` | Số riêng của vé | số | **Khóa chính** |
| `user_id` | Vé của ai | số | **Khóa ngoại → `users`** |
| `token_hash` | Vé đã xáo (hash) | chữ | Duy nhất. Không lưu vé gốc |
| `expires_at` | Lúc vé hết hạn | giờ kèm múi giờ | Bao lâu: [ĐOÁN] chưa chốt |
| `revoked_at` | Lúc vé bị hủy (đăng xuất, xóa tài khoản) | giờ kèm múi giờ | Trống = vé còn dùng được |
| `created_at` | Lúc cấp vé | giờ kèm múi giờ | |

**Trỏ sang bảng khác:**
- `user_id` → `users`: **một–nhiều**. Một người có nhiều vé (mỗi điện thoại một vé); mỗi vé của đúng một người.

### 4. `categories` — nhóm món

Mỗi dòng là một nhóm món trên thực đơn, ví dụ "Cà phê", "Trà" [ĐOÁN: đặc tả chưa có nhóm món].

| Cột | Nghĩa | Kiểu | Khóa / ghi chú |
|---|---|---|---|
| `id` | Số riêng của nhóm | số | **Khóa chính** |
| `name` | Tên nhóm | chữ | |
| `sort_order` | Thứ tự hiện trên thực đơn | số | Số nhỏ hiện trước |
| `created_at` | Lúc tạo | giờ kèm múi giờ | |

**Trỏ sang bảng khác:** không có.

### 5. `products` — món

Mỗi dòng là một món trên thực đơn, kèm giá **hiện tại** (UC03, UC11).

| Cột | Nghĩa | Kiểu | Khóa / ghi chú |
|---|---|---|---|
| `id` | Số riêng của món | số | **Khóa chính** |
| `category_id` | Món thuộc nhóm nào | số | **Khóa ngoại → `categories`** |
| `name` | Tên món | chữ | |
| `description` | Mô tả ngắn | chữ | Có thể để trống [ĐOÁN] |
| `image_url` | Địa chỉ ảnh món | chữ | Có thể để trống [ĐOÁN: đặc tả chưa nói món có ảnh] |
| `base_price` | Giá gốc, là giá size M | số nguyên đồng | Ví dụ `29000` |
| `is_hidden` | Món đang **tạm ẩn** (hết hàng) hay không | đúng / sai | Ẩn thì khách không thấy, server từ chối đơn có món này (UC05) |
| `sort_order` | Thứ tự trong nhóm | số | |
| `created_at`, `updated_at` | Lúc tạo, lúc sửa gần nhất | giờ kèm múi giờ | |

- Bỏ món khỏi thực đơn thì **ẩn** (`is_hidden`), không xóa hẳn [ĐOÁN]. Xóa hẳn hay chỉ ẩn: cần hỏi chủ quán.

**Trỏ sang bảng khác:**
- `category_id` → `categories`: **một–nhiều**. Một nhóm có nhiều món; mỗi món thuộc đúng một nhóm.

### 6. `product_options` — tùy chọn của món

Mỗi dòng là một lựa chọn khách được chọn cho một món: một size, một mức đá hoặc một mức đường (UC04).

| Cột | Nghĩa | Kiểu | Khóa / ghi chú |
|---|---|---|---|
| `id` | Số riêng của tùy chọn | số | **Khóa chính** |
| `product_id` | Tùy chọn của món nào | số | **Khóa ngoại → `products`** |
| `option_group` | Nhóm tùy chọn: `size`, `ice` (đá), `sugar` (đường) | chữ | Mỗi nhóm khách chọn đúng một |
| `name` | Tên hiện cho khách, ví dụ "L", "50% đá" | chữ | Có những mức đá, đường nào: [ĐOÁN] |
| `price_delta` | Tiền cộng thêm vào giá gốc | số nguyên đồng | Ví dụ size L `+6000`, đá `0`. Đá, đường có tính thêm tiền không: cần hỏi chủ quán |
| `is_default` | Có phải lựa chọn mặc định không | đúng / sai | Có mức mặc định không: cần hỏi chủ quán |
| `is_hidden` | Tạm ẩn lựa chọn này | đúng / sai | Ví dụ tạm hết size L |
| `sort_order` | Thứ tự hiện trong nhóm | số | |

- **Giá 1 ly** = `base_price` của món + `price_delta` của size, đá, đường đã chọn. **Server** cộng, app không cộng.
- Chủ quán "sửa giá theo size" (UC11): màn quản lý hiện giá M và L đầy đủ, server tự đổi ra giá gốc và tiền cộng thêm.

**Trỏ sang bảng khác:**
- `product_id` → `products`: **một–nhiều**. Một món có nhiều tùy chọn; mỗi tùy chọn thuộc đúng một món.

### 7. `orders` — đơn hàng

Mỗi dòng là một đơn mang đi của một khách: giờ lấy, cách trả, trạng thái và **các con số tiền đã chốt lúc đặt** (UC05–UC07, UC10, UC14).

| Cột | Nghĩa | Kiểu | Khóa / ghi chú |
|---|---|---|---|
| `id` | Số riêng của đơn (dùng bên trong server) | số | **Khóa chính** |
| `order_code` | **Mã đơn** khách đưa ở quầy | chữ | Duy nhất. Khác `id` để không ai đoán được đơn của người khác [ĐOÁN]. Số hay QR: cần hỏi chủ quán |
| `user_id` | Khách đặt đơn | số | **Khóa ngoại → `users`** |
| `request_id` | **Mã yêu cầu duy nhất** app gửi kèm mỗi lần đặt | chữ | Duy nhất theo từng khách. Mất mạng bấm lại thì server thấy mã này đã có và trả lại đơn cũ, không tạo đơn thứ hai (UC05) |
| `status` | Trạng thái đơn | chữ | `placed` (đã đặt), `preparing` (đang pha), `ready` (xong), `picked_up` (đã nhận), `cancelled` (đã hủy) — khớp `schema.sql`. Không có "chờ chuyển khoản": đơn VietQR chưa trả là `placed` có `paid_at` trống; server trả thêm `payment_status` (xem [api.md](api.md#trạng-thái-đơn-và-trạng-thái-trả-tiền)). Ai đổi sang "đang pha", "xong": nhân viên quầy hoặc chủ quán (UC15) |
| `pickup_at` | Giờ khách tới lấy | giờ kèm múi giờ | Phải trong 6:30 – 21:00 giờ Việt Nam; server kiểm tra lại |
| `payment_method` | Cách trả: `cash` (tiền mặt tại quầy), `vietqr` (chuyển khoản) | chữ | |
| `payment_deadline` | Hạn chót chuyển khoản | giờ kèm múi giờ | Chỉ đơn VietQR: lúc tạo đơn + 15 phút. Trống với đơn tiền mặt. Server khởi động lại vẫn đọc được hạn này để tự hủy (UC14) |
| `paid_at` | Lúc quán xác nhận đã nhận tiền | giờ kèm múi giờ | Trống = chưa trả. Ai/cái gì xác nhận: cần hỏi chủ quán |
| `voucher_id` | Voucher đã dùng | số | **Khóa ngoại → `vouchers`**. Có thể để trống |
| `voucher_code` | Mã voucher, **chép lại lúc bán** | chữ | Có thể để trống |
| `subtotal` | Tạm tính: cộng các dòng món | số nguyên đồng | Server tính |
| `voucher_discount` | Số tiền voucher giảm | số nguyên đồng | Server tính. `0` nếu không dùng |
| `points_used` | Số điểm khách dùng | số | `0` nếu không dùng. Luật điểm: cần hỏi chủ quán |
| `points_discount` | Số tiền giảm nhờ điểm | số nguyên đồng | Server tính |
| `total` | **Tổng tiền phải trả** | số nguyên đồng | = tạm tính − hai khoản giảm. Đây là số app hiện và nhân viên thu |
| `picked_up_at` | Lúc giao món cho khách | giờ kèm múi giờ | Trống = chưa giao. Ghi một lần, bấm lại không ghi đè (UC10) |
| `picked_up_by` | Nhân viên đã giao món | số | **Khóa ngoại → `users`**. Có thể để trống |
| `cancelled_at` | Lúc đơn bị hủy | giờ kèm múi giờ | Trống = chưa hủy |
| `cancel_reason` | Lý do hủy: `customer` (khách hủy, UC06), `payment_timeout` (quá 15 phút, UC14) | chữ | Có thể để trống |
| `created_at`, `updated_at` | Lúc đặt, lúc đổi gần nhất | giờ kèm múi giờ | `created_at` là "ngày giờ đặt" ở màn Lịch sử |

**Trỏ sang bảng khác:**
- `user_id` → `users`: **một–nhiều**. Một khách có nhiều đơn; mỗi đơn của đúng một khách.
- `picked_up_by` → `users`: **một–nhiều**. Một nhân viên giao nhiều đơn; mỗi đơn do nhiều nhất một nhân viên giao.
- `voucher_id` → `vouchers`: **một–nhiều**. Một voucher dùng được ở nhiều đơn; mỗi đơn dùng nhiều nhất một voucher [ĐOÁN: một đơn dùng mấy voucher cần hỏi chủ quán].

### 8. `order_items` — dòng món trong đơn

Mỗi dòng là một món trong một đơn, kèm tùy chọn, số lượng và **giá đã chép lại lúc bán**.

| Cột | Nghĩa | Kiểu | Khóa / ghi chú |
|---|---|---|---|
| `id` | Số riêng của dòng | số | **Khóa chính** |
| `order_id` | Thuộc đơn nào | số | **Khóa ngoại → `orders`** |
| `product_id` | Là món nào trên thực đơn | số | **Khóa ngoại → `products`**. Dùng để "Đặt lại đơn cũ" (UC08) |
| `product_name` | Tên món **lúc bán** | chữ | Chép lại. Món đổi tên sau này thì hóa đơn cũ vẫn giữ tên cũ |
| `base_price` | Giá gốc **lúc bán** | số nguyên đồng | Chép lại |
| `options` | Các tùy chọn đã chọn **lúc bán**: với mỗi tùy chọn ghi số riêng, nhóm, tên và tiền cộng thêm | danh sách ghi gọn trong một ô (jsonb) | Ví dụ: size L +6000, 50% đá +0, ít đường +0 |
| `unit_price` | Giá 1 ly **lúc bán** = giá gốc + tiền cộng thêm | số nguyên đồng | Server tính rồi chép lại |
| `quantity` | Số lượng | số | Từ 1 trở lên |
| `line_total` | Thành tiền dòng = giá 1 ly × số lượng | số nguyên đồng | Server tính |

**Trỏ sang bảng khác:**
- `order_id` → `orders`: **một–nhiều**. Một đơn có nhiều dòng món (ít nhất một); mỗi dòng thuộc đúng một đơn.
- `product_id` → `products`: **một–nhiều**. Một món xuất hiện ở nhiều dòng của nhiều đơn; mỗi dòng là đúng một món.
- Nhờ bảng này, **`orders` và `products` nối với nhau kiểu nhiều–nhiều** (xem mục "Các mối nối nhiều–nhiều" bên dưới).

### 9. `vouchers` — phiếu giảm giá

Mỗi dòng là một mã voucher khách nhập khi đặt đơn (UC05, UC12).

| Cột | Nghĩa | Kiểu | Khóa / ghi chú |
|---|---|---|---|
| `id` | Số riêng của voucher | số | **Khóa chính** |
| `code` | Mã khách nhập | chữ | Duy nhất. Trùng mã thì server từ chối (UC12) |
| `discount_type` | Giảm theo số tiền hay theo phần trăm | chữ | Cần hỏi chủ quán |
| `discount_value` | Giảm bao nhiêu (số đồng hoặc số %) | số | Cần hỏi chủ quán |
| `max_discount` | Giảm tối đa bao nhiêu đồng (khi giảm theo %) | số nguyên đồng | Có thể để trống. Cần hỏi chủ quán |
| `min_order_amount` | Đơn tối thiểu bao nhiêu mới dùng được | số nguyên đồng | Có thể để trống. Cần hỏi chủ quán |
| `starts_at`, `ends_at` | Bắt đầu và hết hạn | giờ kèm múi giờ | Server từ chối nếu hết hạn trước khi bắt đầu |
| `max_uses` | Tổng số lần được dùng | số | Có thể để trống = không giới hạn. Cần hỏi chủ quán |
| `max_uses_per_customer` | Mỗi khách dùng mấy lần | số | Cần hỏi chủ quán |
| `is_active` | Còn cho dùng không | đúng / sai | |
| `created_by` | Người tạo voucher | số | **Khóa ngoại → `users`**. Ai được tạo: cần hỏi chủ quán |
| `created_at` | Lúc tạo | giờ kèm múi giờ | |

- Không có cột "số lần đã dùng": server đếm các đơn có `voucher_id` này, không tính đơn đã hủy [ĐOÁN]. Đơn hủy có trả lại lượt voucher không: cần hỏi chủ quán.

**Trỏ sang bảng khác:**
- `created_by` → `users`: **một–nhiều**. Một người tạo nhiều voucher; mỗi voucher do một người tạo.

### 10. `point_history` — sổ cộng trừ điểm

Mỗi dòng là **một lần** điểm của một khách thay đổi: cộng khi mua, trừ khi dùng, trả lại khi hủy (UC09).

| Cột | Nghĩa | Kiểu | Khóa / ghi chú |
|---|---|---|---|
| `id` | Số riêng của lần thay đổi | số | **Khóa chính** |
| `user_id` | Điểm của ai | số | **Khóa ngoại → `users`** |
| `order_id` | Do đơn nào sinh ra | số | **Khóa ngoại → `orders`**. Có thể để trống (ví dụ chủ quán chỉnh tay) |
| `points_change` | Số điểm cộng (dương) hoặc trừ (âm) | số | |
| `balance_after` | Số điểm còn lại **sau** lần này | số | Dòng mới nhất của khách = số điểm hiện có. App hiện đúng số này |
| `reason` | Lý do: `earn` (mua được), `spend` (dùng), `refund` (trả lại khi hủy), `adjust` (chỉnh tay) | chữ | [ĐOÁN]. Luật điểm: cần hỏi chủ quán |
| `created_at` | Lúc thay đổi | giờ kèm múi giờ | |

- Chỉ thêm dòng mới, **không sửa, không xóa** dòng cũ. Nhờ vậy luôn lần lại được vì sao khách có số điểm đó.
- Server chặn cùng một đơn cộng điểm hai lần [ĐOÁN].

**Trỏ sang bảng khác:**
- `user_id` → `users`: **một–nhiều**. Một khách có nhiều lần cộng trừ; mỗi lần thuộc một khách.
- `order_id` → `orders`: **một–nhiều**. Một đơn sinh nhiều lần thay đổi (ví dụ trừ điểm lúc đặt, trả lại khi hủy); mỗi lần gắn với nhiều nhất một đơn.

### 11. `devices` — điện thoại nhận thông báo

Mỗi dòng là một điện thoại đã đăng nhập, kèm **địa chỉ nhận thông báo** do Apple hoặc Google cấp ([kiến trúc](kien-truc.md), dịch vụ "báo về điện thoại").

| Cột | Nghĩa | Kiểu | Khóa / ghi chú |
|---|---|---|---|
| `id` | Số riêng của điện thoại | số | **Khóa chính** |
| `user_id` | Điện thoại của ai | số | **Khóa ngoại → `users`** |
| `platform` | `ios` (iPhone, đi qua Apple APNs) hoặc `android` (đi qua Google FCM) | chữ | |
| `push_token` | Địa chỉ nhận thông báo của máy đó (push token) | chữ | Duy nhất. Khách đăng xuất thì xóa dòng |
| `last_seen_at` | Lần cuối app mở trên máy này | giờ kèm múi giờ | Để dọn máy lâu không dùng [ĐOÁN] |
| `created_at` | Lúc đăng ký | giờ kèm múi giờ | |

**Trỏ sang bảng khác:**
- `user_id` → `users`: **một–nhiều**. Một người có nhiều điện thoại; mỗi điện thoại (ở một thời điểm) thuộc một người.

### 12. `notifications` — tin đã báo cho khách

Mỗi dòng là một tin server đã báo cho một người, ví dụ "Đơn #A12 đã xong". Màn Thông báo (màn 10) đọc từ bảng này.

| Cột | Nghĩa | Kiểu | Khóa / ghi chú |
|---|---|---|---|
| `id` | Số riêng của tin | số | **Khóa chính** |
| `user_id` | Tin gửi cho ai | số | **Khóa ngoại → `users`** |
| `order_id` | Tin nói về đơn nào | số | **Khóa ngoại → `orders`**. Có thể để trống (ví dụ tin khuyến mãi [ĐOÁN]) |
| `type` | Loại tin: `order_ready` (món xong), `order_cancelled` (đơn hủy)… | chữ | [ĐOÁN]. Có báo khi đơn tự hủy không: cần hỏi chủ quán |
| `title`, `body` | Tiêu đề và nội dung | chữ | |
| `sent_at` | Lúc đã gửi đi qua Apple/Google | giờ kèm múi giờ | Trống = chưa gửi được |
| `read_at` | Lúc khách mở xem | giờ kèm múi giờ | Trống = chưa đọc |
| `created_at` | Lúc tạo tin | giờ kèm múi giờ | |

- Một tin gửi tới **mọi** điện thoại trong `devices` của người đó, nên bảng này nối với `users`, không nối với từng điện thoại.

**Trỏ sang bảng khác:**
- `user_id` → `users`: **một–nhiều**. Một người nhận nhiều tin; mỗi tin cho một người.
- `order_id` → `orders`: **một–nhiều**. Một đơn có nhiều tin (xong, hủy…); mỗi tin nói về nhiều nhất một đơn.

---

## Tóm tắt các chỗ nối

| Từ bảng (cột) | Trỏ sang | Kiểu nối | Đọc là |
|---|---|---|---|
| `refresh_tokens.user_id` | `users` | một–nhiều | Một người có nhiều vé đăng nhập |
| `products.category_id` | `categories` | một–nhiều | Một nhóm có nhiều món |
| `product_options.product_id` | `products` | một–nhiều | Một món có nhiều tùy chọn |
| `orders.user_id` | `users` | một–nhiều | Một khách có nhiều đơn |
| `orders.picked_up_by` | `users` | một–nhiều | Một nhân viên giao nhiều đơn |
| `orders.voucher_id` | `vouchers` | một–nhiều | Một voucher dùng ở nhiều đơn |
| `order_items.order_id` | `orders` | một–nhiều | Một đơn có nhiều dòng món |
| `order_items.product_id` | `products` | một–nhiều | Một món nằm ở nhiều dòng món |
| `vouchers.created_by` | `users` | một–nhiều | Một người tạo nhiều voucher |
| `point_history.user_id` | `users` | một–nhiều | Một khách có nhiều lần cộng trừ điểm |
| `point_history.order_id` | `orders` | một–nhiều | Một đơn sinh vài lần cộng trừ điểm |
| `devices.user_id` | `users` | một–nhiều | Một người có nhiều điện thoại |
| `notifications.user_id` | `users` | một–nhiều | Một người nhận nhiều tin |
| `notifications.order_id` | `orders` | một–nhiều | Một đơn có nhiều tin |

Mọi khóa ngoại đều là **một–nhiều**. Các mối **nhiều–nhiều** được ghi qua một bảng ở giữa, như mục dưới.

## Các mối nối nhiều–nhiều

| Hai bảng | Vì sao là nhiều–nhiều | Bảng ở giữa |
|---|---|---|
| `orders` ↔ `products` | Một đơn có nhiều món; một món được bán trong nhiều đơn | `order_items` |
| `users` ↔ `vouchers` | Một khách dùng nhiều voucher; một voucher được nhiều khách dùng | `orders` (mỗi đơn ghi khách nào dùng voucher nào) |
| `order_items` ↔ `product_options` | Một dòng món có nhiều tùy chọn (size, đá, đường); một tùy chọn được chọn ở nhiều dòng | **Không có bảng ở giữa**: tùy chọn được **chép lại** vào ô `options` của `order_items` (xem mục dưới) |

## Lưu lại lúc bán

Vấn đề: hôm nay Bạc xỉu giá 32.000đ, tháng sau chủ quán tăng lên 35.000đ.
Nếu hóa đơn cũ chỉ ghi "món số 2" rồi tra giá trong `products`, hóa đơn tháng trước sẽ tự nhảy thành 35.000đ,
và báo cáo doanh thu cũ bị sai.

Cách làm: lúc đặt đơn, server **chép** mọi thứ ảnh hưởng tới tiền vào đơn, và từ đó không sửa nữa.

| Chép gì | Chép từ | Chép vào |
|---|---|---|
| Tên món | `products.name` | `order_items.product_name` |
| Giá gốc | `products.base_price` | `order_items.base_price` |
| Tùy chọn đã chọn (tên, tiền cộng thêm) | `product_options` | `order_items.options` |
| Giá 1 ly, thành tiền dòng | server tính | `order_items.unit_price`, `order_items.line_total` |
| Mã voucher, số tiền giảm | `vouchers.code`, server tính | `orders.voucher_code`, `orders.voucher_discount` |
| Điểm dùng, tiền giảm nhờ điểm, tổng tiền | server tính | `orders.points_used`, `orders.points_discount`, `orders.total` |

- `order_items.product_id` và các số riêng tùy chọn trong `options` vẫn được giữ, **chỉ để** "Đặt lại đơn cũ" (UC08) tìm lại đúng món. Khi đặt lại, giá luôn lấy theo thực đơn **hiện tại**, không lấy giá cũ (UC08).
- Đổi giá khi đã có đơn đang chờ chứa món đó (UC11): với cách này, đơn đã đặt **giữ giá cũ**. Nếu chủ quán muốn khác: cần hỏi chủ quán.

## Chỗ còn cần chốt

- **Các trạng thái đơn** (`orders.status`): đã chốt 5 giá trị của `schema.sql`, nhân viên/chủ quán đổi sang "đang pha", "xong" (UC15, [api.md](api.md)). Chủ quán vẫn có thể muốn thêm trạng thái khác.
- **Luật voucher và luật điểm**: các cột của `vouchers` và `point_history.reason` mới là chỗ để sẵn.
- **Xóa tài khoản**: giữ dòng, xóa trắng email là [ĐOÁN]; điểm, voucher và đơn chưa xong xử lý ra sao: cần hỏi chủ quán.
- **Xác nhận tiền VietQR**: `orders.paid_at` do nhân viên bấm hay ngân hàng báo tự động: cần hỏi chủ quán.
- **Thông báo đẩy**: `devices` và `notifications` phục vụ khối "báo về điện thoại" trong [kiến trúc](kien-truc.md), nhưng [use-case.md](use-case.md) vẫn xếp thông báo đẩy ở mục "Để sau". Cần thống nhất.
- **Nhóm món, ảnh món, mô tả món**: đặc tả chưa có, bảng để sẵn [ĐOÁN].

## Dữ liệu nằm ở đâu: trên điện thoại hay chỉ ở server

Điện thoại là **của khách**: ai cũng có thể làm hỏng, sửa hay giả app trên máy mình.
Server là **của quán**: chỉ quán đụng được. Vì thế cái gì liên quan tới tiền, điểm, voucher
thì **sổ gốc nằm ở server**. Điện thoại nhiều lắm chỉ giữ một **bản sao để xem**.

| Mẩu dữ liệu | Trên điện thoại | Ở server | Ghi chú |
|---|---|---|---|
| **Chìa khóa đăng nhập** (token) | **Có**: giữ chìa khóa để không phải nhập mã mỗi lần mở app. Phải cất ở **két sắt của máy** (Keychain trên iPhone, Keystore trên Android), không cất chỗ thường | **Có**, nhưng chỉ bản đã xáo (hash) trong `refresh_tokens` | Mất điện thoại thì quán hủy chìa khóa ở server (`revoked_at`) là máy đó hết dùng được. Cất vào két sắt cần thêm gói cho app: phải hỏi người dùng trước khi thêm |
| **Giỏ hàng tạm** | **Có, chỉ ở đây**: món, size, đá, đường, số lượng | **Không** (không có bảng giỏ hàng) | Chỉ gửi lên server lúc bấm "Đặt trước" (UC05). Giỏ **không ghi tiền** do máy tự tính. Tắt app có còn giỏ không [ĐOÁN]: hiện tại app chưa giữ |
| **Mã 6 số gửi qua email** (OTP) | **Không lưu**: khách gõ vào, app gửi lên server rồi bỏ đi | **Có**, chỉ bản đã xáo (hash) trong `otp_codes` | Chỉ server biết mã đúng là gì, nên chỉ server quyết định đúng hay sai, còn hạn hay hết |
| **Đơn** | **Bản sao để xem**: mã đơn, trạng thái, giờ lấy, món | **Sổ gốc**: `orders`, `order_items` | Khi hai bên khác nhau thì **server đúng**. Mất mạng có hiện bản sao lần tải trước không: cần hỏi chủ quán (UC07) |
| **Tiền** (giá, thành tiền, tổng tiền) | **Chỉ hiện** con số server gửi về | **Sổ gốc**: server tính và chép vào đơn lúc bán | App không tự cộng, kể cả cộng thử cho khách xem trước |
| **Giảm giá** (voucher, điểm) | **Chỉ hiện** số tiền giảm server gửi về. Khách gõ mã voucher, app chỉ chuyển mã đó lên | **Sổ gốc**: `orders.voucher_discount`, `orders.points_discount` | Voucher có dùng được không cũng do server trả lời |
| **Điểm** | **Chỉ hiện** số điểm server gửi về | **Sổ gốc**: `point_history` | App không tự cộng điểm sau khi mua, không tự trừ khi dùng |
| **Lượt dùng voucher** | **Không có** | **Chỉ ở server**: đếm từ các đơn trong `orders` | Một máy không thể biết người khác đã dùng voucher đó bao nhiêu lần |
| **Mã để gửi thông báo về máy** (push token) | **Có**: Apple hoặc Google cấp cho máy, app gửi lên server | **Có**: `devices.push_token` | Mã này chỉ là "địa chỉ nhà" để gửi tin tới đúng máy, không mở khóa được tài khoản. Khách đăng xuất thì server xóa |

## Những thứ app KHÔNG được tự tính

App chỉ hiện con số server gửi về. Lý do chung: **app trên điện thoại có thể bị sửa, có thể là bản cũ,
và đồng hồ máy có thể sai**, còn server thì quán giữ và chỉ có một bản.

1. **Tổng tiền của đơn** (giá 1 ly, thành tiền, tổng).
   - **Vì sao:** người rành máy có thể sửa app để tự ghi "tổng 1.000đ". Nếu quán tin con số đó thì thu sai tiền.
   - Giá cũng có thể **vừa đổi** khi món đang nằm trong giỏ: chỉ server biết giá lúc này là bao nhiêu.
   - Nhân viên thu đúng số server trả về (UC10), không thu theo số trên máy khách.
2. **Giảm giá từ voucher.**
   - **Vì sao:** voucher còn hạn không, đơn đủ tối thiểu chưa, còn lượt không, đều cần thông tin
     chỉ server có: giờ thật (máy khách có thể chỉnh lùi ngày) và số lần **mọi khách** đã dùng.
   - Hai khách cùng dùng lượt cuối của một voucher cùng lúc: chỉ server đứng giữa mới cho đúng một người dùng được.
3. **Điểm: cộng, trừ và số điểm còn lại.**
   - **Vì sao:** điểm đổi được ra tiền. Nếu app tự cộng thì sửa app là có điểm vô hạn.
   - Đơn bị hủy, bị tự hủy hay mất mạng bấm lại: chỉ server nhìn thấy đủ để không cộng hai lần, không trừ nhầm.
4. **Hạn 15 phút chuyển khoản và chuyện tự hủy đơn** (UC14).
   - **Vì sao:** đồng hồ điện thoại có thể sai, và khách có thể tắt app. Server đếm theo giờ của nó và
     tự hủy đơn kể cả khi không ai mở app. Đồng hồ đếm ngược trên màn chỉ để khách xem, đọc từ `payment_deadline` server gửi.
5. **Món còn bán không, giờ lấy có hợp lệ không.**
   - **Vì sao:** món có thể vừa bị tạm ẩn sau khi khách tải thực đơn, và app bản cũ có thể cho chọn giờ sai.
     App vẫn chặn trước cho khách đỡ mất công, nhưng **server mới là người quyết định** (UC05).
