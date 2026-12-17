---
description: Soát một câu SQL theo 5 điều của dự án, in bảng ĐẠT / KHÔNG ĐẠT — chỉ đọc, không chạy câu đó
argument-hint: "<câu SQL> hoặc <đường dẫn file .sql>"
allowed-tools: Read, Grep, Glob
---

Soát câu SQL sau theo 5 điều của dự án CàPhê Go:

```
$ARGUMENTS
```

## Luật cứng

- **KHÔNG chạy** câu SQL này, dù chỉ để thử: không psql, không `docker compose exec`, không Adminer, không gọi lên cơ sở dữ liệu nào. Chỉ đọc chữ của câu.
- Nếu phần trên là đường dẫn tới file `.sql` có trong repo thì đọc file đó (đọc thôi) và soát toàn bộ file.
- Phần trên trống → hỏi người dùng câu SQL cần soát rồi dừng.
- Muốn biết kiểu cột hay luật của bảng thì đọc `api/db/schema.sql` và `api/db/migrations/` (không hỏi database).
- Không tự sửa câu SQL, không sửa file nào. Chỉ báo cáo.

## 5 điều và cách chấm

1. **Tiền và giờ**
   - KHÔNG ĐẠT nếu tiền hoặc điểm dùng số lẻ gần đúng: kiểu `real`, `float`, `double precision`, `money`, ép `::float`/`::real`, hay số thập phân như `0.1` nhân vào tiền. Tiền của dự án là số nguyên đồng (`int`/`bigint`); `numeric` chấp nhận được.
   - KHÔNG ĐẠT nếu tính "hôm nay", "ngày", "giờ" bằng `current_date`, `now()::date`, `date_trunc(...)`, `extract(...)`, `to_char(...)` hoặc `::date` mà không đổi sang `AT TIME ZONE 'Asia/Ho_Chi_Minh'`; tạo cột `timestamp` không kèm múi giờ (phải là `timestamptz`); hoặc `SET TIME ZONE` sang múi khác.
   - Câu không đụng tới tiền lẫn giờ → ĐẠT, ghi "không có tiền hay giờ".
2. **Không xóa dữ liệu quan trọng** (khách, đơn, món)
   - Bảng quan trọng: `users`, `orders`, `order_items`, `products`, `product_options`, `categories`, `point_history`.
   - KHÔNG ĐẠT nếu có `DELETE`, `TRUNCATE`, `DROP TABLE`, `DROP COLUMN` hay `ALTER TABLE … DROP` lên các bảng này, kể cả trong `WITH`, kể cả do `ON DELETE CASCADE` kéo theo.
   - Gợi ý đúng cách: khách xóa tài khoản thì ghi `deleted_at` và xóa trắng `email`; đơn thì đổi `status` sang `cancelled`; món thì đặt `is_hidden = true`; sổ điểm chỉ thêm dòng.
   - Ngoại lệ duy nhất: file `api/db/seeds/*.sql` (dữ liệu mẫu, xóa sạch rồi nạp lại) — ĐẠT nhưng ghi rõ "file dữ liệu mẫu, chỉ chạy trên máy lập trình".
3. **Đổi cấu trúc bảng chỉ ở file riêng**
   - Câu đổi cấu trúc: `CREATE`/`ALTER`/`DROP`/`RENAME` bảng, cột, chỉ mục, ràng buộc, kiểu, hàm (trừ hàm `pg_temp.`), `TRUNCATE` không tính ở đây.
   - ĐẠT nếu câu không đổi cấu trúc, hoặc đến từ `api/db/schema.sql` hay `api/db/migrations/NNN_ten.up.sql` / `.down.sql`.
   - KHÔNG ĐẠT nếu đổi cấu trúc ở chỗ khác (câu dán thẳng, `docs/`, mã server…) → ghi "đưa vào một migration mới".
4. **Sửa hoặc xóa phải có điều kiện lọc**
   - Mọi `UPDATE` và `DELETE` (kể cả trong `WITH`) phải có `WHERE` lọc thật sự (hoặc `USING`/`FROM` kèm `WHERE` nối bảng).
   - KHÔNG ĐẠT nếu thiếu `WHERE`, hoặc `WHERE` luôn đúng (`true`, `1 = 1`, `id IS NOT NULL`, `id > 0`…); `TRUNCATE` cũng KHÔNG ĐẠT vì xóa không lọc.
   - Không có `UPDATE`/`DELETE` → ĐẠT, ghi "không có câu sửa/xóa".
5. **Chỉ nhắm tới cơ sở dữ liệu của dự án**
   - Database của dự án: `caphego` trong container `caphego-db` (127.0.0.1:5432), schema `public`.
   - KHÔNG ĐẠT nếu có `\c` / `\connect` sang database khác, `CREATE`/`DROP DATABASE`, `dblink`, `postgres_fdw`, `CREATE SERVER`, `COPY … TO/FROM PROGRAM`, chuỗi kết nối hay `-h` tới máy khác, hoặc tên bảng có tiền tố database/schema lạ (vd `prod.orders`, `khac.public.users`).
   - Không có dấu hiệu nào → ĐẠT, ghi "không chỉ tới database khác".

## Cách báo cáo

In đúng một bảng, 5 dòng theo thứ tự trên, lời thường (không thuật ngữ khi không cần):

| # | Điều | Kết quả | Vì sao |
|---|---|---|---|
| 1 | Tiền chính xác, giờ Việt Nam | ĐẠT / KHÔNG ĐẠT | một câu ngắn, trích đoạn SQL hoặc `file:dòng` |
| 2 | Không xóa khách, đơn, món | … | … |
| 3 | Đổi cấu trúc chỉ ở file riêng | … | … |
| 4 | Sửa/xóa có điều kiện lọc | … | … |
| 5 | Chỉ nhắm database của dự án | … | … |

Sau bảng chỉ thêm một dòng: "Đã soát chữ, chưa chạy câu SQL." Có điều KHÔNG ĐẠT thì thêm tối đa một dòng gợi ý cách sửa cho mỗi điều đó. Không viết gì khác.
