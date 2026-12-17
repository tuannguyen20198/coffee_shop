-- Tạo 1 đơn cho khách Lan: 2 dòng món, dùng voucher GIAM20K, cộng điểm — tất cả trong MỘT giao dịch.
-- Hoặc ghi đủ cả ba bảng (orders, order_items, point_history), hoặc không ghi gì.
-- Đây là bản SQL tay để thử giao dịch; khi có API thì server làm đúng các bước này (CLAUDE.md §7).
--
-- Chạy ở gốc repo (cần migration 002 đã chạy hay chưa đều được, file không đụng cột note):
--   docker compose exec -T db sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < docs/du-lieu/tao-don.sql
-- Hai biến psql để thử (thêm vào sau chữ psql):
--   -v ket_thuc=ROLLBACK   chạy hết rồi hoàn lại, không lưu gì (mặc định: COMMIT)
--   -v sl2=0               số lượng món thứ hai (mặc định 1); 0 thì bị luật quantity >= 1 chặn giữa chừng
--
-- Luật [ĐOÁN, chờ chủ quán chốt], giống dữ liệu mẫu:
--   voucher: đếm lượt bằng các đơn chưa hủy có voucher_id này; giảm không quá tạm tính.
--   điểm: mỗi 10.000đ tổng tiền được 1 điểm (làm tròn xuống), cộng ngay khi đặt theo yêu cầu bài này
--   (dữ liệu mẫu đang cộng khi khách đã nhận món — cần chốt một cách).

\if :{?ket_thuc}
\else
  \set ket_thuc COMMIT
\endif
\if :{?sl2}
\else
  \set sl2 1
\endif
\set email_khach 'lan@example.com'
\set ma_voucher 'GIAM20K'

BEGIN;

-- 1. Khóa dòng của khách: hai lần đặt cùng lúc của một khách phải xếp hàng (lượt voucher, số điểm).
SELECT id AS user_id FROM users
WHERE email = :'email_khach' AND role = 'customer' AND deleted_at IS NULL
FOR UPDATE
\gset

-- 2. Tạo đầu đơn, tiền tạm để 0; tính lại ở bước 5 khi đã có các dòng món.
INSERT INTO orders (order_code, user_id, request_id, status, pickup_at, payment_method,
                    subtotal, voucher_discount, points_used, points_discount, total)
SELECT 'CPG-' || lpad((coalesce(max(substr(order_code, 5)::int), 0) + 1)::text, 4, '0'),
       :user_id, 'tao-don-' || gen_random_uuid(), 'placed', now() + interval '30 minutes', 'cash',
       0, 0, 0, 0, 0
FROM orders
RETURNING id AS order_id, order_code
\gset

-- 3. Dòng món 1: 2 × Cà phê muối, size M, ít đá, ít đường. Giá lấy từ thực đơn và CHÉP lại.
INSERT INTO order_items (order_id, product_id, product_name, base_price, options, unit_price, quantity, line_total)
SELECT :order_id, p.id, p.name, p.base_price,
       jsonb_agg(jsonb_build_object('option_id', o.id, 'group', o.option_group,
                                    'name', o.name, 'price_delta', o.price_delta) ORDER BY o.id),
       p.base_price + sum(o.price_delta), 2, (p.base_price + sum(o.price_delta)) * 2
FROM products p
JOIN product_options o ON o.product_id = p.id AND NOT o.is_hidden
                      AND o.name IN ('M', 'Ít đá', 'Ít đường')
WHERE p.name = 'Cà phê muối' AND NOT p.is_hidden
GROUP BY p.id;

-- 4. Dòng món 2: :sl2 × Bánh tiramisu (bánh không có tùy chọn).
INSERT INTO order_items (order_id, product_id, product_name, base_price, options, unit_price, quantity, line_total)
SELECT :order_id, p.id, p.name, p.base_price, '[]', p.base_price, :sl2, p.base_price * :sl2
FROM products p
WHERE p.name = 'Bánh tiramisu' AND NOT p.is_hidden;

-- Câu nào ở trên lỗi thì giao dịch đã hỏng: hoàn lại ngay, không làm tiếp.
\if :ERROR
  \echo 'LỖI giữa chừng — hoàn lại toàn bộ, không tạo đơn.'
  ROLLBACK;
  \quit
\endif

-- 5. Kiểm tra đủ 2 dòng món, tính tạm tính, khóa voucher rồi xem còn dùng được không.
SELECT count(*) = 2 AS du_mon, sum(line_total) AS tam_tinh
FROM order_items WHERE order_id = :order_id
\gset
\if :du_mon
\else
  \echo 'LỖI: không đủ 2 dòng món (món bị ẩn hoặc không có) — hoàn lại, không tạo đơn.'
  ROLLBACK;
  \quit
\endif

SELECT v.id AS voucher_id, v.code AS voucher_code,
       CASE v.discount_type
         WHEN 'amount'  THEN least(v.discount_value, :tam_tinh)
         ELSE least(:tam_tinh * v.discount_value / 100, coalesce(v.max_discount, :tam_tinh))
       END AS giam_voucher
FROM vouchers v
WHERE upper(v.code) = upper(:'ma_voucher')
  AND v.is_active
  AND now() >= v.starts_at AND now() < v.ends_at
  AND (v.min_order_amount IS NULL OR :tam_tinh >= v.min_order_amount)
  AND (v.max_uses IS NULL OR v.max_uses >
         (SELECT count(*) FROM orders o WHERE o.voucher_id = v.id AND o.status <> 'cancelled'))
  AND (v.max_uses_per_customer IS NULL OR v.max_uses_per_customer >
         (SELECT count(*) FROM orders o WHERE o.voucher_id = v.id AND o.status <> 'cancelled'
                                          AND o.user_id = :user_id))
FOR UPDATE OF v
\gset
\if :{?voucher_id}
\else
  \echo 'DỪNG: voucher' :'ma_voucher' 'không dùng được (hết hạn, hết lượt, tắt hoặc đơn chưa đủ tiền) — hoàn lại, không tạo đơn.'
  ROLLBACK;
  \quit
\endif

-- 6. Ghi tiền vào đơn: tổng = tạm tính − giảm voucher (không dùng điểm).
UPDATE orders
SET subtotal = :tam_tinh,
    voucher_id = :voucher_id, voucher_code = :'voucher_code',
    voucher_discount = :giam_voucher,
    total = :tam_tinh - :giam_voucher
WHERE id = :order_id;

-- 7. Cộng điểm: 10.000đ = 1 điểm; số dư = dòng mới nhất của khách + điểm mới. 0 điểm thì không ghi dòng.
INSERT INTO point_history (user_id, order_id, points_change, balance_after, reason)
SELECT :user_id, o.id, o.total / 10000,
       coalesce((SELECT balance_after FROM point_history
                 WHERE user_id = :user_id ORDER BY created_at DESC, id DESC LIMIT 1), 0) + o.total / 10000,
       'earn'
FROM orders o
WHERE o.id = :order_id AND o.total / 10000 > 0;

-- Xem lại đơn vừa làm (trước khi COMMIT/ROLLBACK).
SELECT o.order_code, o.status, o.subtotal, o.voucher_code, o.voucher_discount, o.total,
       ph.points_change AS diem_cong, ph.balance_after AS diem_con
FROM orders o
LEFT JOIN point_history ph ON ph.order_id = o.id AND ph.reason = 'earn'
WHERE o.id = :order_id;
SELECT product_name, options ->> 0 IS NOT NULL AS co_tuy_chon, unit_price, quantity, line_total
FROM order_items WHERE order_id = :order_id ORDER BY id;

:ket_thuc;
