# API — CàPhê Go

Mọi việc app nhờ server làm: địa chỉ, ai được làm, app gửi gì, server trả gì, lỗi nào.
Chưa có mã; mỗi việc khi làm phải đọc lại use case tương ứng.

- **Nguồn:** [docs/use-case.md](use-case.md) (UC01–UC15), [docs/erd.md](erd.md), `api/db/schema.sql`,
  migration `api/db/migrations/002_them_ghi_chu_don.up.sql` (cột `orders.note`).
- **Đăng nhập:** [ADR 0003](adr/0003-dang-nhap.md).
- **Trạng thái:** đã được người dùng duyệt ngày 18/12/2026. Chỗ "cần hỏi chủ quán" vẫn chưa chốt.
- **Chưa chia trang:** danh sách trả đầy đủ một lần. Chia trang làm ở bài 5.3.

## Quy ước chung

- Mọi địa chỉ bắt đầu bằng `/api/v1`. Gửi lên và trả về đều là JSON (`Content-Type: application/json`).
- **Tiền** là số nguyên đồng (`29000`). **App không gửi giá** lên server; mọi số tiền, giảm giá, điểm do server tính.
- **Giờ** gửi và trả theo ISO 8601 có múi giờ, ví dụ `2026-12-18T07:30:00+07:00`.
  Giờ mở cửa, "hôm nay" của báo cáo đều tính theo giờ Việt Nam (Asia/Ho_Chi_Minh).
- **Việc cần đăng nhập** gửi kèm `Authorization: Bearer <access_token>` (xem [ADR 0003](adr/0003-dang-nhap.md)).
- **Bấm lại không tạo hai lần:** đặt đơn có `request_id`; hủy đơn, giao đơn, đổi trạng thái, đăng xuất
  bấm lại vẫn ra cùng kết quả; tạo voucher xem mục [Gửi lại khi tạo voucher](#gửi-lại-khi-tạo-voucher).

### Khuôn trả lời

Thành công (HTTP 200, hoặc 201 khi vừa tạo mới):

```json
{ "data": { "status": "ok" } }
```

Lỗi:

```json
{
  "error": {
    "code": "PRODUCT_UNAVAILABLE",
    "message": "Có món trong giỏ đã hết, bạn bỏ ra rồi đặt lại nhé.",
    "details": { "product_ids": [7] }
  }
}
```

- `code`: mã cố định, tiếng Anh, app dựa vào đây để rẽ nhánh. Không đổi tên mã đã phát hành.
- `message`: câu tiếng Việt, app hiện thẳng cho người dùng.
- `details`: có thể không có. Lỗi kiểm tra ô ghi `details.fields`, ví dụ `{"fields": {"email": "Email không đúng định dạng."}}`.

### Lỗi việc nào cũng có thể gặp

| HTTP | `code` | Khi nào | `message` mẫu |
|---|---|---|---|
| 400 | `VALIDATION_FAILED` | Thiếu ô, sai kiểu, sai định dạng | "Thông tin gửi lên chưa đúng." |
| 401 | `UNAUTHENTICATED` | Chưa đăng nhập, token sai hoặc hết hạn | "Bạn cần đăng nhập lại." |
| 403 | `FORBIDDEN` | Đúng người nhưng sai vai trò | "Tài khoản của bạn không làm được việc này." |
| 404 | `NOT_FOUND` | Địa chỉ không có | "Không tìm thấy." |
| 500 | `INTERNAL_ERROR` | Lỗi phía server | "Máy chủ đang gặp sự cố, bạn thử lại sau nhé." |

Mất mạng do app tự xử lý (báo mất mạng, giữ nguyên chữ đã nhập, cho bấm lại), không có trong bảng.

## Danh sách 24 việc

Vai trò: **khách** (`customer`), **nhân viên** (`staff`), **chủ quán** (`owner`). Chủ quán làm được mọi việc của nhân viên.

| # | Việc (UC) | Ai được làm | Địa chỉ | App gửi lên | Server trả về (`data`) | Lỗi riêng |
|---|---|---|---|---|---|---|
| 1 | Gửi mã đăng nhập (UC01) | Ai cũng được | `POST /api/v1/auth/otp` | `email` | `sent: true`, `resend_after_seconds` | 400 `EMAIL_INVALID` · 429 `OTP_TOO_SOON` (gửi lại quá sớm) · 502 `EMAIL_SEND_FAILED` |
| 2 | Nhập mã, đăng nhập (UC01) | Ai cũng được | `POST /api/v1/auth/otp/verify` | `email`, `code` (6 số) | `access_token`, `access_expires_at`, `refresh_token`, `user {id, email, role}` | 400 `OTP_WRONG` (`details.attempts_left`) · 400 `OTP_EXPIRED` · 429 `OTP_TOO_MANY_ATTEMPTS` |
| 3 | Giữ đăng nhập | Đã đăng nhập | `POST /api/v1/auth/refresh` | `refresh_token` | cặp `access_token`, `access_expires_at`, `refresh_token` mới (vé cũ bị hủy) | 401 `REFRESH_INVALID` |
| 4 | Đăng xuất | Đã đăng nhập | `POST /api/v1/auth/logout` | `refresh_token` | `logged_out: true` (bấm lại vẫn vậy) | — |
| 5 | Xem mình là ai | Đã đăng nhập | `GET /api/v1/me` | — | `id`, `email`, `role` | — |
| 6 | Xóa tài khoản (UC02) | Khách | `DELETE /api/v1/me` | — | `deleted: true` | 409 `ACCOUNT_HAS_OPEN_ORDERS` (chỉ có nếu chủ quán chốt là chặn) |
| 7 | Xem thực đơn (UC03) | Ai cũng được, **không cần đăng nhập** | `GET /api/v1/menu` | — | `categories[]` → `products[]` {`id`, `name`, `description`, `image_url`, `price` (giá size M), `options {size[], ice[], sugar[]}`}; mỗi tùy chọn có `id`, `name`, `price_delta`, `is_default`. Món tạm ẩn không có | — |
| 8 | Xem tạm tính giỏ (UC05) | Khách | `POST /api/v1/orders/quote` | `items[]`, `voucher_code`, `points_to_use` như việc 9 | `items[]` kèm `unit_price`, `line_total`; `subtotal`, `voucher_discount`, `points_discount`, `total`. **Không tạo đơn**, chỉ để xem | các lỗi món, voucher, điểm như việc 9 |
| 9 | Đặt đơn mang đi (UC05, UC08) | Khách | `POST /api/v1/orders` | `request_id`, `items[] {product_id, option_ids[], quantity}`, `pickup_at`, `payment_method` (`cash` / `vietqr`), `voucher_code`?, `points_to_use`?, `note`?. **Không gửi giá** | đơn đầy đủ như việc 11. Mới tạo: 201. `request_id` đã có: 200 kèm đúng đơn cũ | 409 `PRODUCT_UNAVAILABLE` (`details.product_ids`) · 400 `OPTION_INVALID` · 400 `PICKUP_TIME_INVALID` · 409 `VOUCHER_INVALID` (`details.reason`) · 409 `POINTS_NOT_ENOUGH` · 409 `REQUEST_ID_REUSED` |
| 10 | Lịch sử đơn (UC07, UC08) | Khách | `GET /api/v1/orders` | — | mọi đơn của chính mình, mới nhất trước: `order_code`, `status`, `payment_status`, `pickup_at`, `total`, `item_count`, `created_at` | — |
| 11 | Xem một đơn (UC07, UC08, UC10) | Khách (đơn của mình); nhân viên, chủ quán (mọi đơn) | `GET /api/v1/orders/{order_code}` | — | `order_code`, `status`, `payment_method`, `payment_status`, `payment_deadline`, `paid_at`, `vietqr` (nếu trả chuyển khoản), `pickup_at`, `items[]` (`product_id`, `product_name`, `options[]`, `unit_price`, `quantity`, `line_total`), `subtotal`, `voucher_code`, `voucher_discount`, `points_used`, `points_discount`, `total`, `note`, `cancel_reason`, `created_at` | 404 `ORDER_NOT_FOUND` (đơn của người khác cũng 404) |
| 12 | Hủy đơn (UC06) | Khách (đơn của mình) | `POST /api/v1/orders/{order_code}/cancel` | — | đơn với `status: cancelled` (hủy lại vẫn vậy) | 404 `ORDER_NOT_FOUND` · 409 `ORDER_ALREADY_PREPARING` · 409 `ORDER_NOT_CANCELLABLE` |
| 13 | Xem điểm (UC09) | Khách | `GET /api/v1/me/points` | — | `balance` | — |
| 14 | Giao đơn ở quầy (UC10) | Nhân viên, chủ quán | `POST /api/v1/orders/{order_code}/pickup` | — | đơn với `status: picked_up`, `picked_up_at`, `already_picked_up` (chỉ ghi một lần) | 404 `ORDER_NOT_FOUND` · 409 `ORDER_CANCELLED` · 409 `PAYMENT_PENDING` |
| 15 | Thực đơn để quản lý (UC11) | Chủ quán | `GET /api/v1/admin/menu` | — | như việc 7, thêm món đang ẩn, `is_hidden`, `price_m`, `price_l` | — |
| 16 | Thêm món (UC11) | Chủ quán | `POST /api/v1/admin/products` | `category_id`, `name`, `description`?, `price_m`, `price_l` (chỉ đồ uống) | món vừa tạo | 404 `CATEGORY_NOT_FOUND` |
| 17 | Sửa món, tạm ẩn món (UC11) | Chủ quán | `PATCH /api/v1/admin/products/{id}` | chỉ ô đổi: `name`, `description`, `price_m`, `price_l`, `is_hidden` | món sau khi sửa | 404 `PRODUCT_NOT_FOUND` |
| 18 | Tạo voucher (UC12) | Chủ quán (tạm; ai được giao: cần hỏi chủ quán) | `POST /api/v1/admin/vouchers` | `code`, `discount_type` (`amount` / `percent`), `discount_value`, `max_discount`?, `min_order_amount`?, `starts_at`, `ends_at`, `max_uses`?, `max_uses_per_customer`? | voucher vừa tạo (201), hoặc voucher cũ y hệt (200) | 409 `VOUCHER_CODE_EXISTS` · 400 `VOUCHER_DATES_INVALID` |
| 19 | Báo cáo ngày (UC13) | Chủ quán | `GET /api/v1/admin/reports/daily?date=YYYY-MM-DD` (bỏ trống = hôm nay, giờ Việt Nam) | — | `date` và các con số chủ quán chốt (số đơn, doanh thu, đơn hủy, món bán chạy…). Ngày không có đơn trả số 0 | 400 `DATE_INVALID` |
| 20 | Kiểm tra server (đã có) | Ai cũng được | `GET /api/v1/health` | — | `status: "ok"` | — |
| 21 | Thông tin quán | Ai cũng được, **không cần đăng nhập** | `GET /api/v1/shop` | — | `name`, `address`, `open_time` (`"06:30"`), `close_time` (`"21:00"`), `time_zone` (`"Asia/Ho_Chi_Minh"`) | — |
| 22 | Đánh dấu đang pha / xong (UC15) | Nhân viên, chủ quán | `POST /api/v1/orders/{order_code}/status` | `status` (`preparing` / `ready`) | đơn sau khi đổi (gửi lại đúng trạng thái đang có vẫn trả 200) | 404 `ORDER_NOT_FOUND` · 409 `STATUS_TRANSITION_INVALID` · 409 `PAYMENT_PENDING` |
| 23 | Xem một món (UC04) | Ai cũng được, **không cần đăng nhập** | `GET /api/v1/menu/products/{id}` | — | `id`, `category {id, name}`, `name`, `description`, `image_url`, `price` (giá size M), `is_available`, `options {size[], ice[], sugar[]}` như việc 7. **Món tạm ẩn vẫn trả**, kèm `is_available: false` | 404 `PRODUCT_NOT_FOUND` |
| 24 | Đơn của quán chưa giao (UC10, UC15) | Nhân viên, chủ quán | `GET /api/v1/staff/orders` | — | mọi đơn `placed` / `preparing` / `ready`, giờ lấy sớm nhất trước: `order_code`, `status`, `payment_method`, `payment_status`, `pickup_at`, `items[]` (`product_name`, `options[]`, `quantity`), `note`, `created_at` | 400 `VALIDATION_FAILED` (gửi ô lọc) |

Dấu `?` là ô không bắt buộc. Ngoài các lỗi riêng, việc nào cũng có thể gặp các [lỗi chung](#lỗi-việc-nào-cũng-có-thể-gặp).

**Không có địa chỉ riêng:**
- **UC04 (bỏ vào giỏ):** giỏ nằm trên điện thoại.
- **UC14 (tự hủy đơn VietQR quá 15 phút):** server tự chạy theo giờ, dựa vào `orders.payment_deadline`.
- **UC08 (đặt lại đơn cũ):** app lấy món cũ ở việc 11, so với thực đơn ở việc 7 để biết món nào còn bán.

## Ví dụ: đặt đơn (việc 9)

App gửi:

```json
{
  "request_id": "6f1c2b4e-8a0d-4c1e-9b7a-2f5d3e1a9c00",
  "items": [
    { "product_id": 4, "option_ids": [26, 28, 31], "quantity": 2 },
    { "product_id": 19, "option_ids": [], "quantity": 1 }
  ],
  "pickup_at": "2026-12-18T07:30:00+07:00",
  "payment_method": "cash",
  "voucher_code": "GIAM20K",
  "note": "ít ngọt giúp em"
}
```

Server trả (201):

```json
{
  "data": {
    "order_code": "CPG-0007",
    "status": "placed",
    "payment_method": "cash",
    "payment_status": "not_required",
    "payment_deadline": null,
    "pickup_at": "2026-12-18T07:30:00+07:00",
    "items": [
      { "product_id": 4, "product_name": "Cà phê muối", "options": [{"group": "size", "name": "M"}, {"group": "ice", "name": "Ít đá"}, {"group": "sugar", "name": "Ít đường"}], "unit_price": 35000, "quantity": 2, "line_total": 70000 },
      { "product_id": 19, "product_name": "Bánh tiramisu", "options": [], "unit_price": 35000, "quantity": 1, "line_total": 35000 }
    ],
    "subtotal": 105000,
    "voucher_code": "GIAM20K",
    "voucher_discount": 20000,
    "points_used": 0,
    "points_discount": 0,
    "total": 85000,
    "note": "ít ngọt giúp em",
    "created_at": "2026-12-18T06:55:12+07:00"
  }
}
```

## Luật server phải giữ

### Đặt đơn và tạm tính (việc 8, 9)

- Tạm tính (việc 8) **chỉ để xem**. Đặt đơn (việc 9) luôn tính lại từ thực đơn hiện tại, không tin số của lần tạm tính.
- Server kiểm tra lại mọi thứ app đã chặn: món còn bán, tùy chọn thuộc món đó, `quantity` ≥ 1, giờ lấy hợp lệ.
- Món hết: từ chối **cả đơn**, không tạo đơn thiếu món (`PRODUCT_UNAVAILABLE`, `details.product_ids`).
- `request_id`: cùng khách gửi lại cùng `request_id` → trả đúng đơn cũ (200), không tạo đơn thứ hai.
  Cùng `request_id` mà giỏ khác → `REQUEST_ID_REUSED`. App chỉ tạo `request_id` mới khi khách sửa giỏ, giờ lấy, voucher, điểm hoặc cách trả.
- `VOUCHER_INVALID` có `details.reason`: `expired` (hết hạn hoặc chưa tới ngày), `used_up` (hết lượt), `per_customer_limit`
  (khách đã dùng đủ lượt), `min_order` (chưa đủ tiền tối thiểu), `inactive` (đã tắt), `not_found` (không có mã này).
- `note`: không bắt buộc; app cũ không gửi thì vẫn đặt được (migration 002).

### Giờ mở cửa (việc 9, 21)

- Giờ mở cửa **6:30 – 21:00** giờ Việt Nam, theo [use-case.md](use-case.md).
- Server đọc từ cấu hình `OPEN_TIME` / `CLOSE_TIME` trong `api/.env` (mặc định `06:30` / `21:00`), không ghi cứng trong mã.
- App lấy giờ ở việc 21 để hiện banner và giới hạn ô chọn giờ, không ghi cứng.
- `pickup_at` ngoài giờ → `PICKUP_TIME_INVALID`. Giờ lấy sớm nhất sau mấy phút, có cho hẹn sang hôm sau không: cần hỏi chủ quán.

### Trạng thái đơn và trạng thái trả tiền

- `status` (đúng 5 giá trị trong `schema.sql`): `placed` (đã đặt) → `preparing` (đang pha) → `ready` (xong) → `picked_up` (đã nhận);
  hoặc `cancelled` (đã hủy). Không có `awaiting_payment`.
- `payment_status` do server suy ra, không lưu thành cột riêng:

| `payment_status` | Khi nào |
|---|---|
| `not_required` | `payment_method = cash` (thu tại quầy) |
| `unpaid` | `payment_method = vietqr` và `paid_at` trống |
| `paid` | `payment_method = vietqr` và `paid_at` đã có |

- **Ai đổi gì:**

| Từ → sang | Ai / cái gì | Việc |
|---|---|---|
| `placed` → `preparing` | Nhân viên, chủ quán. Đơn VietQR chưa trả thì bị chặn (`PAYMENT_PENDING`) | 22 |
| `preparing` → `ready` | Nhân viên, chủ quán | 22 |
| `placed` → `cancelled` | Khách (UC06) | 12 |
| `placed` → `cancelled` | Server, đơn VietQR quá hạn trả (UC14) | — |
| `placed` / `preparing` / `ready` → `picked_up` | Nhân viên, chủ quán. Đơn VietQR chưa trả thì bị chặn | 14 |

- Đi lùi hoặc nhảy sai (ví dụ `ready` → `preparing`, đổi đơn đã hủy) → `STATUS_TRANSITION_INVALID`.
- Hủy đơn đang `preparing` / `ready` → `ORDER_ALREADY_PREPARING` ("Quán đã bắt đầu pha, không hủy được nữa.");
  đơn đã `picked_up` → `ORDER_NOT_CANCELLABLE`.

### Gửi lại khi tạo voucher

- Gửi lại đúng `code`, **nội dung y hệt** voucher đã có và do chính người đó tạo → trả 200 kèm voucher cũ, không tạo thêm.
- Cùng `code` nhưng nội dung khác, hoặc người khác tạo → 409 `VOUCHER_CODE_EXISTS`. Chưa cần cột `request_id` cho bảng `vouchers`.

### Đăng nhập và quyền

- Cách đăng nhập, thời hạn vé: [ADR 0003](adr/0003-dang-nhap.md).
- Khách xem đơn của người khác → 404 (không phải 403), để không ai dò được mã đơn.
- Tài khoản đã xóa (`deleted_at` có giá trị) → mọi vé bị hủy, gọi gì cũng 401.

## Còn cần hỏi chủ quán

- Xác nhận đã nhận tiền VietQR (ai ghi `paid_at`, tự động hay nhân viên xem): còn ở mục "Để sau". Trước khi có, đơn VietQR không pha và không giao được.
- Mã đơn là số hay QR; giờ lấy sớm nhất; hẹn sang hôm sau.
- Luật voucher và điểm (cộng lúc đặt hay lúc nhận món, voucher và điểm có dùng chung không, hủy đơn có trả lại không).
- Xóa tài khoản khi còn đơn chưa xong (`ACCOUNT_HAS_OPEN_ORDERS`).
- Ai được tạo voucher; báo cáo ngày gồm những số nào.
- Thông báo đẩy (đăng ký điện thoại, màn thông báo): để sau, bảng `devices` và `notifications` đã sẵn.

## Lọc và sắp xếp

Gửi qua đường dẫn (query string), không gửi trong thân. Server **chỉ nhận đúng các ô và giá trị dưới đây**;
không gửi ô nào thì trả như cũ. Danh sách vẫn trả đủ một lần, chưa chia trang.

### Thực đơn (việc 7) — `GET /api/v1/menu`

| Ô | Giá trị nhận | Ý nghĩa |
|---|---|---|
| `category_id` | số nguyên dương | Chỉ món của nhóm đó. Nhóm không có → 404 `CATEGORY_NOT_FOUND` ("Không có nhóm món này.") |
| `q` | chữ, tối đa 50 ký tự | Tìm trong **tên món**, không phân biệt hoa thường, có dấu hay không (`tra` ra "Trà đào cam sả"). Để trống = không tìm |
| `sort` | `price`, `-price`, `name`, `-name` | Giá (size M) rẻ trước / đắt trước; tên A→Z / Z→A theo bảng chữ tiếng Việt. Bỏ trống = thứ tự của quán |

- Kết quả vẫn là `categories[]` → `products[]` như việc 7. Nhóm giữ thứ tự của quán, `sort` chỉ đổi chỗ món **trong từng nhóm**.
  Nhóm không còn món nào sau khi lọc thì không có trong `categories`.
- Món tạm ẩn vẫn không có, dù lọc hay tìm.
- Ví dụ: `GET /api/v1/menu?category_id=2&sort=price` → chỉ nhóm Trà, món rẻ trước.

### Lịch sử đơn của khách (việc 10) — `GET /api/v1/orders`

| Ô | Giá trị nhận | Ý nghĩa |
|---|---|---|
| `status` | một hoặc nhiều trong `placed`, `preparing`, `ready`, `picked_up`, `cancelled`, cách nhau dấu phẩy | Chỉ đơn đang ở các trạng thái đó, ví dụ `status=placed,preparing` (đơn chưa xong) |
| `sort` | `-created_at` | Mới nhất trước. Đây cũng là thứ tự mặc định; không có cách xếp nào khác |

- Vẫn chỉ đơn của chính mình. Ví dụ: `GET /api/v1/orders?status=cancelled&sort=-created_at`.

### Ô lạ, giá trị lạ

Trả 400 `VALIDATION_FAILED`, `message` "Cách lọc hoặc sắp xếp chưa đúng.", `details.fields` ghi từng ô sai bằng câu tiếng Việt
(sai mấy ô báo đủ mấy ô). Các trường hợp: ô không có trong bảng (`?order_by=price`), giá trị ngoài danh sách
(`?sort=cost`, `?status=done`), `category_id` không phải số nguyên dương, `q` dài quá 50 ký tự, cùng một ô gửi hai lần.

```json
{
  "error": {
    "code": "VALIDATION_FAILED",
    "message": "Cách lọc hoặc sắp xếp chưa đúng.",
    "details": { "fields": { "sort": "Không sắp xếp được theo \"cost\". Chỉ nhận: price, -price, name, -name." } }
  }
}
```

Giá trị app gửi không bao giờ được ghép vào câu SQL: lọc dùng tham số `$1`, `$2`; tìm tên và sắp xếp món làm ở `services/menuService.js`.

## Phân trang

Chỉ **lịch sử đơn của khách (việc 10)** được chia trang. Thực đơn (việc 7) chỉ có khoảng 20 món nên vẫn trả đủ một lần.
Mục này thay cho câu "chưa chia trang" ở đầu file và ở mục [Lọc và sắp xếp](#lọc-và-sắp-xếp), riêng với việc 10.

### Gửi lên — `GET /api/v1/orders`

| Ô | Giá trị nhận | Mặc định | Ý nghĩa |
|---|---|---|---|
| `page` | số nguyên 1 – 100000 | `1` | Trang thứ mấy, đếm từ 1 |
| `per_page` | số nguyên 1 – 100 | `20` | Mỗi trang bao nhiêu đơn |

- Dùng chung được với `status` và `sort` ở mục [Lọc và sắp xếp](#lọc-và-sắp-xếp):
  `GET /api/v1/orders?status=placed,preparing&page=2&per_page=10`.
- Thứ tự luôn là mới nhất trước; hai đơn cùng giờ tạo thì xếp theo mã nội bộ, nên lật trang không bị trùng hay sót đơn.

### Server trả về

`data` **vẫn là danh sách đơn** như việc 10 (app cũ đọc `data` vẫn chạy, chỉ thấy trang đầu). Thông tin trang nằm ở `meta`, cạnh `data`:

```json
{
  "data": [
    { "order_code": "CPG-0007", "status": "cancelled", "payment_status": "not_required", "pickup_at": "…", "total": 35000, "item_count": 1, "created_at": "…" }
  ],
  "meta": { "page": 1, "per_page": 3, "total": 4, "has_next": true }
}
```

| Ô trong `meta` | Ý nghĩa |
|---|---|
| `page` | Đang ở trang mấy |
| `per_page` | Mỗi trang bao nhiêu đơn |
| `total` | Tổng số đơn **sau khi lọc** theo `status` (không lọc thì là mọi đơn của khách) |
| `has_next` | Còn trang sau không (`page × per_page < total`) |

- Xin trang quá cuối (ví dụ `page=4` khi chỉ có 7 đơn, 3 đơn mỗi trang): 200, `data: []`, `has_next: false`, không báo lỗi.
- Khách chưa có đơn: `{"data": [], "meta": {"page": 1, "per_page": 20, "total": 0, "has_next": false}}`.

### Xin sai

Trả 400 `VALIDATION_FAILED`, `details.fields` ghi từng ô sai bằng câu tiếng Việt. Chỉ sai một ô chia trang thì `message` chính là câu của ô đó:

| Gửi | `message` |
|---|---|
| `per_page=500` | "Mỗi trang tối đa 100 đơn, bạn đang xin 500." |
| `per_page=0`, `per_page=abc`, `per_page=2.5` | "Số đơn mỗi trang là số nguyên từ 1 đến 100." |
| `page=0`, `page=-1`, `page=abc` | "Số trang là số nguyên từ 1 đến 100000, ví dụ page=2." |
| sai cả `page` và `per_page` | "Số trang hoặc số đơn mỗi trang chưa đúng." |
| sai cả ô lọc (`status`, `sort`) lẫn ô trang | "Cách lọc hoặc sắp xếp chưa đúng." (như mục Lọc và sắp xếp) |

Gửi cùng một ô hai lần (`?page=1&page=2`) cũng bị từ chối. `LIMIT` / `OFFSET` dùng tham số `$3`, `$4`, không ghép chuỗi.

## Đăng nhập

Đăng nhập bằng mã 6 số gửi qua email, cho cả 3 vai trò (việc 1–5, [ADR 0003](adr/0003-dang-nhap.md)), dùng ba bảng có sẵn
`users`, `otp_codes`, `refresh_tokens`. Mục này **thay cho cột "Server trả về" và "Lỗi riêng" của việc 1** trong bảng 22 việc
(không còn `sent`, `resend_after_seconds`, `EMAIL_INVALID`, `OTP_TOO_SOON`, `EMAIL_SEND_FAILED` ở việc 1).

### Luồng

```
app ── POST /auth/otp {email} ─────────────▶ server: sinh mã 6 số, lưu bản băm, gửi email
app ◀─ "Nếu email hợp lệ, mã đã được gửi." ─
app ── POST /auth/otp/verify {email, code} ▶ server: đúng mã → tạo khách nếu chưa có
app ◀─ access_token (15 phút) + refresh_token (30 ngày)
app ── Authorization: Bearer <access_token> ▶ các việc cần đăng nhập
app ── POST /auth/refresh {refresh_token} ─▶ cặp vé mới, vé dài cũ bị thu hồi
app ── POST /auth/logout {refresh_token} ──▶ thu hồi vé dài
```

### Xin mã (việc 1) — `POST /api/v1/auth/otp`

- Gửi `{"email": "..."}`. Mã 6 số sinh ngẫu nhiên (`crypto.randomInt`), **sống 5 phút**; xin mã mới thì chỉ mã mới nhất dùng được.
- **Luôn trả cùng một câu**, dù email có tài khoản hay chưa, sai định dạng, hay gửi email bị lỗi:

```json
{ "data": { "message": "Nếu email hợp lệ, mã đã được gửi." } }
```

- Email sai định dạng: không lưu, không gửi gì. App nên tự kiểm định dạng trước khi gửi, vì server không báo email gõ sai.
- Gửi email lỗi: mã không được lưu và không tính vào lượt của email; server chỉ ghi lỗi của hãng email vào log, không ghi mã.
- Gửi ô lạ (ví dụ `role`) hoặc không phải JSON object: 400 `VALIDATION_FAILED` như mọi việc.

**Giới hạn lượt:** mỗi **email** và mỗi **IP** tối đa **5 lần trong 15 phút** (khung trượt). Quá thì:

```json
{
  "error": {
    "code": "OTP_RATE_LIMITED",
    "message": "Bạn đã xin mã quá 5 lần trong 15 phút, thử lại sau 12 phút nhé.",
    "details": { "retry_after_seconds": 702 }
  }
}
```

| Đếm theo | Đếm gì | Lưu ở đâu |
|---|---|---|
| Email (không phân biệt hoa thường) | Số mã đã cấp trong 15 phút | Bảng `otp_codes` (cột `created_at`) |
| IP | Mọi lần gọi được nhận, kể cả email sai định dạng và lần bị chặn vì email | Bộ nhớ của server (bảng không có cột IP). Tắt server là mất số đếm; chạy nhiều server thì mỗi server đếm riêng |

Lần bị chặn (429) không tạo mã, không gửi email. Đặt server sau proxy thì phải bật `trust proxy` của Express mới lấy đúng IP khách.

### Nhập mã (việc 2) — `POST /api/v1/auth/otp/verify`

- Gửi `{"email": "...", "code": "012345"}` (`code` là chuỗi đúng 6 chữ số).
- Sai: 400 `OTP_WRONG`, "Mã không đúng, bạn còn N lần thử.", `details.attempts_left`.
- **Sai đến lần thứ 5 thì mã bị hủy:** 429 `OTP_TOO_MANY_ATTEMPTS`; từ đó nhập cả mã đúng cũng bị từ chối, phải xin mã mới.
- Hết 5 phút, đã dùng, hoặc chưa xin mã: 400 `OTP_EXPIRED`, "Mã đã hết hạn, bạn bấm gửi lại mã nhé."
- Đúng: email chưa có tài khoản thì tạo **khách** mới (nhân viên, chủ quán do quán tạo sẵn). Trả:
  `access_token`, `access_expires_at`, `refresh_token`, `user {id, email, role}`.

### Vé

| Vé | Sống | Dạng | Server lưu gì |
|---|---|---|---|
| Vé ngắn `access_token` | 15 phút | JWT ký HS256 bằng `AUTH_SECRET` | Không lưu; mỗi lần gọi kiểm chữ ký và hạn |
| Vé dài `refresh_token` | 30 ngày | 32 byte ngẫu nhiên (43 ký tự) | Chỉ bản băm SHA-256 ở `refresh_tokens.token_hash` |

Mã 6 số cũng chỉ lưu bản băm (HMAC-SHA256 có khóa `AUTH_SECRET`, gắn với email) ở `otp_codes.code_hash`.
Không có khóa thì người đọc được database cũng không thử ngược ra mã.

### Đổi vé (việc 3) — `POST /api/v1/auth/refresh`

- Gửi `{"refresh_token": "..."}`. Mỗi lần đổi: cấp **cặp vé mới**, **thu hồi vé dài cũ**.
- **Vé dài đã thu hồi mà bị dùng lại** (đã đổi rồi, hoặc đã đăng xuất): coi như vé bị lộ → **thu hồi mọi phiên** của người đó
  (mọi vé dài trên mọi máy), trả 401 `REFRESH_INVALID`. Người đó đăng nhập lại bằng mã là dùng tiếp được.
- Vé sai, hết 30 ngày, tài khoản đã xóa: 401 `REFRESH_INVALID`, "Phiên đăng nhập đã hết, bạn đăng nhập lại nhé."
- App phải gọi đổi vé **một lần một lúc**: hai lần cùng lúc với cùng vé dài thì lần sau bị coi là dùng lại và mọi phiên bị thu hồi.

### Đăng xuất (việc 4) — `POST /api/v1/auth/logout`

- Gửi `{"refresh_token": "..."}`; thu hồi vé dài đó. Bấm lại, vé sai hay đã thu hồi đều trả `{"data": {"logged_out": true}}`.
- Vé ngắn đang có vẫn dùng được tới khi hết 15 phút (không lưu nên không thu hồi được); app tự xóa vé khi đăng xuất.

### Việc cần đăng nhập

Gửi `Authorization: Bearer <access_token>`. Thiếu vé, sai dạng, sai chữ ký, hết hạn, hoặc tài khoản đã xóa: 401 `UNAUTHENTICATED`,
"Bạn cần đăng nhập lại." App gặp 401 thì đổi vé (việc 3) rồi gọi lại một lần; đổi vé cũng 401 thì về màn đăng nhập.

### Biến môi trường (`api/.env`, mẫu ở `api/.env.example`)

| Biến | Mặc định | Ý nghĩa |
|---|---|---|
| `AUTH_SECRET` | (bắt buộc, ≥ 32 ký tự) | Khóa ký vé ngắn và băm mã. Đổi khóa = mọi vé ngắn và mã đang chờ hết hiệu lực |
| `OTP_TTL_SECONDS` | `300` | Mã sống bao lâu |
| `OTP_MAX_ATTEMPTS` | `5` | Nhập sai tối đa mấy lần |
| `OTP_RATE_LIMIT`, `OTP_RATE_WINDOW_SECONDS` | `5`, `900` | Mỗi email / IP xin tối đa mấy lần trong bao nhiêu giây |
| `EMAIL_MODE` | `file` | Cách gửi email. Chưa chọn hãng: `file` = ghi thư vào hộp thư giả trên máy, chỉ khi phát triển (`NODE_ENV=production` thì từ chối) |
| `EMAIL_FROM` | `CàPhê Go <no-reply@caphego.local>` | Người gửi |
| `EMAIL_MAILBOX_DIR` | `api/.dev-mailbox/` | Thư mục hộp thư giả (đã chặn Git, file quyền 600) |

Không ghi khóa hay thông tin gửi email vào mã. **Mã không bao giờ được ghi ra log server**, kể cả khi gửi lỗi
(không còn `EMAIL_MODE=console`).

## Phân quyền

Ba vai trò: khách (`customer`), nhân viên (`staff`), chủ quán (`owner`). Lập từ cột "Ai được làm" ở bảng 22 việc.

### Vai trò lấy từ đâu

- Server đọc mã người dùng trong vé ngắn (`sub`), rồi **tra vai trò trong database** (`users.role`, tài khoản chưa xóa).
  Không tin ô `role` ghi trong vé, cũng không tin vai trò hay ô nào app gửi lên (thân, header, query).
- Vì vậy đổi vai trò một người trong database có hiệu lực ngay ở lần gọi sau, không chờ vé 15 phút hết hạn.
- Vé sửa tay hoặc ký bằng khóa khác: sai chữ ký → 401 `UNAUTHENTICATED`.

### Bảng quyền

✅ được làm · **401** `UNAUTHENTICATED` "Bạn cần đăng nhập lại." · **403** `FORBIDDEN` "Tài khoản của bạn không làm được việc này."

| # | Việc | Chưa đăng nhập | Khách | Nhân viên | Chủ quán |
|---|---|---|---|---|---|
| 1, 2 | Gửi mã, nhập mã đăng nhập | ✅ | ✅ | ✅ | ✅ |
| 3, 4 | Giữ đăng nhập, đăng xuất (kiểm bằng `refresh_token`) | ✅ | ✅ | ✅ | ✅ |
| 5 | Xem mình là ai | 401 | ✅ | ✅ | ✅ |
| 6 | Xóa tài khoản | 401 | ✅ (chính mình) | 403 | 403 |
| 7, 20, 21 | Thực đơn, kiểm tra server, thông tin quán | ✅ | ✅ | ✅ | ✅ |
| 8 | Tạm tính giỏ | 401 | ✅ | 403 | 403 |
| 9 | Đặt đơn | 401 | ✅ | 403 | 403 |
| 10 | Lịch sử đơn | 401 | ✅ (chỉ đơn của mình) | 403 | 403 |
| 11 | Xem một đơn | 401 | ✅ đơn của mình · đơn người khác 404 `ORDER_NOT_FOUND` | ✅ mọi đơn | ✅ mọi đơn |
| 12 | Hủy đơn | 401 | ✅ đơn của mình · đơn người khác 404 `ORDER_NOT_FOUND` | 403 | 403 |
| 13 | Xem điểm | 401 | ✅ | 403 | 403 |
| 14 | Giao đơn ở quầy | 401 | 403 | ✅ | ✅ |
| 15–19 | Quản lý thực đơn, voucher, báo cáo | 401 | 403 | 403 | ✅ |
| 22 | Đánh dấu đang pha / xong | 401 | 403 | ✅ | ✅ |
| 23 | Xem một món | ✅ | ✅ | ✅ | ✅ |
| 24 | Đơn của quán chưa giao | 401 | 403 | ✅ | ✅ |

- Thứ tự kiểm: chưa đăng nhập → 401; sai vai trò → 403; đúng vai trò nhưng đơn không phải của mình → 404.
- Khách đổi mã đơn sang đơn người khác nhận **404** `ORDER_NOT_FOUND` "Không tìm thấy đơn này." như đơn không có,
  không phải 403, để không dò được mã đơn nào có thật (mục "Đăng nhập và quyền").
- Chủ quán làm được mọi việc của nhân viên; không làm việc chỉ dành cho khách (6, 8–10, 12, 13).
- Việc 13, 15–19, 21 chưa có trong server (gọi vào trả 404 `NOT_FOUND`); khi làm phải theo đúng bảng này.
- Mã: bộ chặn vai trò ở `api/src/routes/identity.js`; kiểm đơn của ai ở `api/src/services/orderLifecycleService.js`.
- Test: `api/tests/permissions.test.js` (khách Lan, khách Bảo, nhân viên; cần `DATABASE_URL`).

## Xem một món (việc 23) — `GET /api/v1/menu/products/{id}`

Thêm ngày 19/12/2026 (người dùng duyệt) cho màn Chi tiết món (UC04). Ai cũng xem được, không cần đăng nhập, như việc 7.

- **Khác việc 7:** món **tạm ẩn vẫn trả về**, kèm `is_available: false`, để app hiện "Món tạm hết" khi khách mở một món vừa hết
  (thực đơn ở việc 7 vẫn không có món tạm ẩn). Món đang bán: `is_available: true`.
- Tùy chọn tạm ẩn không có (như việc 7). `price` là giá size M; giá từng tùy chọn ở `price_delta`.
  Số tiền app hiện ở màn này **chỉ để xem**; tiền thật do server tính ở việc 8, 9.
- `id` không có, hoặc sai dạng (không phải số nguyên dương, ví dụ `abc`, `0`, `1.5`): 404 `PRODUCT_NOT_FOUND`, "Không tìm thấy món này."
  (sai dạng cũng 404, như mã đơn ở việc 11).

```json
{
  "data": {
    "id": 4,
    "category": { "id": 1, "name": "Cà phê" },
    "name": "Cà phê muối",
    "description": "Lớp kem muối béo nhẹ.",
    "image_url": null,
    "price": 35000,
    "is_available": true,
    "options": {
      "size":  [{ "id": 28, "name": "M", "price_delta": 0, "is_default": true }, { "id": 29, "name": "L", "price_delta": 10000, "is_default": false }],
      "ice":   [{ "id": 25, "name": "Không đá", "price_delta": 0, "is_default": false }, "…"],
      "sugar": [{ "id": 30, "name": "Không đường", "price_delta": 0, "is_default": false }, "…"]
    }
  }
}
```

## Báo tin trực tiếp

Thêm ngày 20/12/2026 (người dùng yêu cầu) cho màn Theo dõi đơn: khách không phải bấm Tải lại, quán đổi trạng thái là app biết ngay.
Dùng WebSocket (gói `ws` ở server). Đây là kênh, không phải một việc trong "Danh sách 24 việc".

### Địa chỉ kênh

```
ws://<máy chủ>/api/v1/orders/{order_code}/live
```

- Chạy thử trên máy: `ws://localhost:3000/api/v1/orders/CPG-0006/live`; máy ảo Android: `ws://10.0.2.2:3000/api/v1/orders/CPG-0006/live`.
  Khi server chạy https thì dùng `wss://`.
- Mỗi kênh là **một đơn**. Theo dõi đơn nào thì nối kênh của đơn đó.
- Ai nối được: chỉ **khách chủ đơn**. Nhân viên, chủ quán không có kênh này.
- Gọi địa chỉ này bằng HTTP thường (không xin nâng lên WebSocket, ví dụ bấm Try it out ở `/docs`): **426** `UPGRADE_REQUIRED`,
  "Địa chỉ này là kênh WebSocket, cần nối bằng app."

### Cách gửi vé

- Gửi **vé ngắn** (`access_token`, như các việc khác) trong header của lần bắt tay WebSocket:
  `Authorization: Bearer <access_token>`. Không gửi vé trên địa chỉ (`?token=`) vì địa chỉ hay bị ghi vào log.
- Flutter (`dart:io`): `WebSocket.connect(url, headers: {'Authorization': 'Bearer $accessToken'})`.
- Server kiểm vé **ngay lúc nối**, theo cùng thứ tự các việc khác. Sai thì từ chối luôn ở bước bắt tay
  (không mở kênh), trả HTTP thường với khuôn lỗi chung `{"error": {…}}`:

| Trường hợp | HTTP | `code` |
|---|---|---|
| Thiếu vé, vé sai, vé hết hạn, tài khoản đã xóa | 401 | `UNAUTHENTICATED` |
| Vé của nhân viên / chủ quán | 403 | `FORBIDDEN` |
| Đơn không có, mã sai dạng, hoặc đơn của người khác | 404 | `ORDER_NOT_FOUND` |
| Địa chỉ WebSocket khác địa chỉ trên | 404 | `NOT_FOUND` |

- Gặp 401: app đổi vé (việc 3) rồi nối lại.
- **Vé hết hạn khi đang nối**: đúng lúc vé ngắn hết hạn (15 phút sau khi ký), server đóng kênh với mã đóng **4401**.
  App đổi vé rồi nối lại; lần nối lại nhận ngay trạng thái hiện tại nên không sót tin.

### Các tin gửi xuống

Chỉ server gửi xuống; app không cần gửi gì lên (tin gửi lên bị bỏ qua). Mỗi tin là một chuỗi JSON, chỉ có một loại:

```json
{ "type": "order_status", "data": { "order_code": "CPG-0006", "status": "preparing" } }
```

| Ô | Ý nghĩa |
|---|---|
| `type` | Luôn là `order_status`. Gặp `type` khác thì app bỏ qua (để sau này thêm loại tin mới không làm hỏng app cũ). |
| `data.order_code` | Mã đơn của kênh. |
| `data.status` | Trạng thái đơn: `placed` · `preparing` · `ready` · `picked_up` · `cancelled` (như mục "Trạng thái đơn và trạng thái trả tiền"). |

Tin chỉ có mã đơn và trạng thái; muốn biết thêm (lý do hủy, giờ nhận…) thì app gọi việc 11.

Khi nào có tin:

- **Ngay khi nối** (cả lần đầu và mỗi lần nối lại sau khi mất mạng): một tin với trạng thái **hiện tại** của đơn.
  Đơn đã đổi trong lúc mất kết nối thì app thấy trạng thái mới nhất, không nhận lại từng bước đã qua.
- **Mỗi lần trạng thái đơn đổi**, sau khi server đã ghi xong: nhân viên bấm đang pha / xong (việc 22), giao ở quầy (việc 14),
  và cả khi chính khách hủy đơn (việc 12, để máy khác của khách cũng biết).
  Bấm lại đúng trạng thái đang có (không đổi gì) thì không có tin.
- Chỉ chủ đơn nhận: tin gửi theo kênh của đơn, và chỉ chủ đơn nối được vào kênh đó.

### Giữ kết nối

- Server gửi ping mỗi 30 giây; không nhận pong trước lần ping sau thì đóng kết nối đó (điện thoại mất mạng không kịp báo).
- App nên tự nối lại khi kênh đóng (trừ khi đơn đã `picked_up` / `cancelled`), chờ tăng dần (1 giây, 2, 4… tối đa 30 giây).

### Giới hạn hiện tại

- Server giữ danh sách kết nối trong bộ nhớ của **một** tiến trình. Chạy nhiều tiến trình server (nhiều máy) thì tin đổi trạng thái
  ở máy này không tới khách nối vào máy kia — khi đó cần kênh chung giữa các máy (chưa cần).
- Đơn VietQR tự hủy khi quá hạn (UC14) chưa có trong server, nên chưa có tin cho trường hợp đó.
- Mã: kênh ở `api/src/routes/liveRoutes.js`, giữ kết nối và gửi tin ở `api/src/services/liveHub.js`, gửi tin sau khi đổi trạng thái
  ở `api/src/services/orderLifecycleService.js`. Test: `api/tests/liveUpdates.test.js` (Lan nhận tin đơn của Lan, Bảo không nhận; cần `DATABASE_URL`).

## Đơn của quán (việc 24) — `GET /api/v1/staff/orders`

Thêm ngày 20/12/2026 (người dùng duyệt) cho màn "Đơn của quán" của nhân viên (`docs/wireframe/don-cua-quan.html`).
Trước đó nhân viên chỉ mở được từng đơn bằng mã (việc 11).

- **Ai gọi được:** nhân viên, chủ quán. Khách: 403 `FORBIDDEN`. Chưa đăng nhập: 401.
- **Đơn nào:** mọi đơn đang `placed` / `preparing` / `ready` của mọi khách, kể cả đơn hẹn lấy ngày khác [ĐOÁN — chủ quán chưa chốt
  có tách theo ngày không]. Đơn `picked_up` / `cancelled` không có.
- **Thứ tự:** giờ lấy (`pickup_at`) sớm nhất trước; cùng giờ lấy thì đơn đặt trước đứng trước.
- Trả đủ một lần, chưa chia trang, không nhận ô lọc nào: gửi ô lạ (ví dụ `?status=ready`) → 400 `VALIDATION_FAILED`.
- Không có tiền (nhân viên chỉ cần món và trạng thái); cần thì xem việc 11.
- Nút chuyển trạng thái ở app dùng việc đã có: `placed` → `preparing` → `ready` ở việc 22, `ready` → `picked_up` ở việc 14.
  Đơn VietQR `payment_status: unpaid` thì hai việc này trả 409 `PAYMENT_PENDING`, nên app khóa nút.

```json
{
  "data": [
    {
      "order_code": "CPG-0007",
      "status": "placed",
      "payment_method": "cash",
      "payment_status": "not_required",
      "pickup_at": "2026-12-21T08:00:00+07:00",
      "items": [
        { "product_name": "Cà phê muối", "options": [{ "group": "size", "name": "M" }, { "group": "ice", "name": "Ít đá" }, { "group": "sugar", "name": "Ít đường" }], "quantity": 2 },
        { "product_name": "Bánh tiramisu", "options": [], "quantity": 1 }
      ],
      "note": null,
      "created_at": "2026-12-20T19:02:11+07:00"
    }
  ]
}
```

- Mã: `api/src/routes/orderRoutes.js`, `listShopOrders` ở `api/src/services/orderLifecycleService.js`, `listOpenForShop` ở
  `api/src/repositories/orderRepository.js`. Test: `api/tests/shopOrders.test.js`.

## Thông báo đẩy

Đơn chuyển sang **sẵn sàng** (`ready`, việc 22) thì server gửi thông báo qua Firebase Cloud Messaging (FCM) tới **mọi điện thoại của chủ đơn**, kể cả khi app đang đóng. Khách chỉ nhận thông báo đơn của mình. Kênh WebSocket ở mục [Báo tin trực tiếp](#báo-tin-trực-tiếp) vẫn giữ nguyên, dùng khi màn Theo dõi đơn đang mở.

### Hai việc mới

| # | Việc | Ai được làm | Địa chỉ | App gửi lên | Server trả về (`data`) | Lỗi riêng |
|---|---|---|---|---|---|---|
| 25 | Đăng ký mã điện thoại | Khách | `PUT /api/v1/me/push-tokens` | `token` (mã FCM của điện thoại), `platform` (`android` / `ios`) | `registered: true` (gửi lại cùng mã vẫn 200) | — |
| 26 | Xóa mã điện thoại (bấm Đăng xuất) | Khách | `DELETE /api/v1/me/push-tokens/{token}` | — (mã nằm trên địa chỉ, app mã hóa URL) | `removed: true` (bấm lại, mã không có, mã của người khác: vẫn vậy) | — |

Lỗi theo [khuôn chung](#lỗi-việc-nào-cũng-có-thể-gặp): 400 `VALIDATION_FAILED` (thiếu hoặc sai `token` / `platform`, ô lạ; chi tiết trong `details.fields`) · 401 `UNAUTHENTICATED` · 403 `FORBIDDEN` (nhân viên, chủ quán).

- `token`: chỉ chữ, số và `:` `_` `-`, dài 1–4096 ký tự.
- Một mã chỉ thuộc một người. Cùng điện thoại, người khác đăng nhập và gọi việc 25 thì mã chuyển sang người mới.

### App làm khi nào

- **Đăng nhập xong**, và mỗi lần Firebase cấp mã mới: gọi việc 25.
- **Bấm Đăng xuất:** gọi việc 26 **trước** việc 4, lúc vé còn dùng được. Việc 26 lỗi (mất mạng) thì vẫn đăng xuất.
- **Xóa tài khoản (việc 6):** server tự xóa mọi mã của khách, app không cần gọi việc 26.

### Thông báo gửi xuống

| Khi nào | Tiêu đề | Nội dung | `data` (app đọc để mở đúng đơn) |
|---|---|---|---|
| Đơn chuyển sang `ready` | `CàPhê Go` | `Đơn {order_code} của bạn đã sẵn sàng`, vd "Đơn CPG-0042 của bạn đã sẵn sàng" | `type: "order_ready"`, `order_code` |

- **Chỉ gửi khi trạng thái thật sự đổi.** Bấm "Xong" lần nữa trên đơn đã `ready` thì không gửi lại. Đang pha (`preparing`) thì không gửi.
- **Gửi chạy nền**, sau khi đã ghi xong trạng thái. Firebase chậm hay lỗi không làm việc 22 chậm hay lỗi theo; lần đó không gửi lại.
- **Mã không còn dùng được thì xóa khỏi danh sách.** Firebase trả `messaging/registration-token-not-registered` (đã gỡ app, mã hết hạn) hay `messaging/invalid-registration-token` (mã sai dạng) thì server xóa mã đó. Lỗi khác (mạng, Firebase bận) thì giữ lại.

### Cấu hình và dữ liệu

- **Khóa:** server đọc khóa tài khoản dịch vụ Firebase từ file ở `FIREBASE_KEY_PATH` (`api/.env`, mẫu ở `api/.env.example`; đường dẫn tương đối tính từ `api/`). Bỏ trống thì server vẫn chạy, việc 25 và 26 vẫn ghi mã, chỉ không gửi thông báo. Có đặt mà file không có thì server dừng ngay lúc khởi động.
- **Bảng `push_tokens`** (migration `api/db/migrations/003_them_bang_push_tokens.up.sql` / `.down.sql`): `user_id`, `platform`, `token` (duy nhất), `created_at`, `last_seen_at`.
- **Log server:** chỉ ghi số máy đã gửi và số mã đã xóa, không bao giờ ghi mã điện thoại hay nội dung khóa.

### Giới hạn hiện tại

- **iOS chưa nhận được thông báo:** cần chứng chỉ APNs của tài khoản Apple Developer trả phí. Server đã nhận `platform: ios`.
- **Chưa lưu thông báo đã gửi** vào bảng `notifications`; màn Thông báo trong app chưa có.

- Mã: `api/src/routes/pushRoutes.js`, `api/src/services/pushService.js` (gửi, lọc mã hỏng), `api/src/repositories/pushTokenRepository.js`; gọi gửi ở `publishIfChanged` trong `api/src/services/orderLifecycleService.js`. Test: `api/tests/pushNotifications.test.js` (bộ gửi giả, không gửi thật).
