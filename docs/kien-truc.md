# Kiến trúc CàPhê Go

Tài liệu này giải thích hệ thống gồm những phần nào, mỗi phần lo việc gì,
và khi nào hệ thống nhờ tới dịch vụ bên ngoài. Không cần biết lập trình để đọc.

- **Quy mô:** một quán, khoảng 120 ly vào giờ cao điểm.
- **Ba vai trò:** khách (customer), nhân viên quầy (staff), chủ quán (owner).
- **Công nghệ đã chốt:** xem [ADR 0002](adr/0002-chon-cong-nghe.md).

## Sơ đồ

```text
┌─────────────────────────────┐
│  Điện thoại của khách,      │
│  nhân viên, chủ quán        │
│  ┌───────────────────────┐  │
│  │   App CàPhê Go        │  │  (1) App
│  │   (Flutter)           │  │
│  └───────────┬───────────┘  │
└──────────────┼──────────────┘
               │ Internet (https)
┌──────────────┼───────────────────────────────────┐
│  Máy chủ của quán (chạy bằng Docker Compose)     │
│              ▼                                   │
│  ┌───────────────────────┐   ┌────────────────┐  │
│  │  Máy chủ API          │──▶│  Kho dữ liệu   │  │
│  │  (Node.js + Express)  │◀──│  (PostgreSQL)  │  │
│  └───┬───────┬───────┬───┘   └────────────────┘  │
│      │ (2)   │       │                (3)        │
└──────┼───────┼───────┼───────────────────────────┘
       ▼       ▼       ▼
 ┌─────────┐ ┌──────────────┐ ┌──────────┐
 │ Email   │ │ Báo về       │ │ VietQR / │   Dịch vụ bên ngoài
 │ (gửi mã)│ │ điện thoại   │ │ ngân hàng│
 └─────────┘ └──────────────┘ └──────────┘
```

Mũi tên chỉ ai gọi ai. App **chỉ nói chuyện với Máy chủ API**. App không bao
giờ tự gọi email, ngân hàng hay kho dữ liệu.

## Các khối và việc của từng khối

### (1) App CàPhê Go: "quầy thu ngân trên điện thoại"

Một app dùng chung cho cả ba vai trò. Đăng nhập xong, ai thấy màn hình của người đó.

- **Khách:** xem thực đơn, chọn món, đặt đơn mang đi, chọn trả tiền mặt hay
  VietQR, theo dõi đơn, xem điểm.
- **Nhân viên quầy:** nhận đơn, đổi trạng thái đơn. Việc cụ thể: cần hỏi chủ quán.
- **Chủ quán:** sửa thực đơn, xem báo cáo ngày.
- **Không làm:** không tự tính tiền, giảm giá hay điểm. App chỉ hiện con số
  máy chủ gửi về.

### (2) Máy chủ API: "người quản lý ca"

Chương trình chạy liên tục trên máy chủ, là nơi quyết định mọi việc.

- Kiểm tra ai đang dùng app và người đó được làm gì.
- Nhận đơn, **tính tiền, giảm giá, điểm**.
- Giữ luật của quán, ví dụ: đơn chuyển khoản quá 15 phút chưa trả thì tự hủy.
- Là phần **duy nhất** được nhờ dịch vụ bên ngoài.

### (3) Kho dữ liệu PostgreSQL: "sổ sách của quán"

Nơi cất mọi thứ cần nhớ lâu: tài khoản, thực đơn, đơn hàng, điểm, voucher.
Chỉ Máy chủ API được đọc và ghi vào sổ.

### Docker Compose: "cái hộp đựng"

Gói Máy chủ API và Kho dữ liệu vào chung một chỗ, bật tắt bằng một lệnh. Máy
nào cũng chạy giống nhau, từ máy lập trình tới máy chủ thật.

## Ba dịch vụ bên ngoài: dùng lúc nào

| Dịch vụ | Dùng lúc nào | Ví dụ | Nếu dịch vụ trục trặc |
|---|---|---|---|
| **Email** | Có người đăng nhập | Khách nhập email → máy chủ gửi mã 6 số | Không đăng nhập mới được. Ai đang đăng nhập vẫn dùng bình thường |
| **Báo về điện thoại** | Đơn đổi trạng thái, nhất là khi **món xong** | "Đơn #A12 đã xong, mời bạn tới lấy" | Khách mở app vẫn thấy trạng thái đơn |
| **VietQR** | Khách chọn trả bằng chuyển khoản | App hiện mã QR, khách quét bằng app ngân hàng | Khách vẫn trả được tiền mặt |

- **Email:** chọn hãng gửi email nào: cần bổ sung.
- **Báo về điện thoại:** iPhone phải đi qua dịch vụ của Apple (APNs), Android
  qua dịch vụ của Google (FCM). Không có đường nào khác.
- **VietQR:** cách biết tiền đã về (nhân viên tự xem tài khoản hay ngân hàng
  báo tự động): cần hỏi chủ quán.

## Một đơn đi qua các khối thế nào

1. Khách đặt món trên **App**. App gửi đơn lên **Máy chủ API**.
2. Máy chủ tính tiền, ghi đơn vào **Kho dữ liệu**, rồi gửi lại số tiền và
   mã VietQR nếu khách chọn chuyển khoản.
3. Nhân viên thấy đơn mới trên App của họ và bắt đầu pha.
4. Pha xong, nhân viên bấm "xong". Máy chủ nhờ dịch vụ **báo về điện thoại**
   báo cho khách.
5. Khách tới quầy, đưa mã đơn, nhận món.
