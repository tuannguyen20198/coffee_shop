-- Bốn câu hỏi hay gặp về dữ liệu CàPhê Go. Chỉ đọc (SELECT), không đổi dữ liệu.
-- Cấu trúc bảng: api/db/schema.sql. Chạy (ở gốc repo, chỉ cho phép đọc):
--   docker compose exec -T -e PGOPTIONS='-c default_transaction_read_only=on' db \
--     sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < docs/du-lieu/cau-hoi.sql

-- 1. Hôm nay (giờ Việt Nam) mỗi nhóm món bán được bao nhiêu tiền, không tính đơn đã hủy (tiền món trước khi trừ voucher/điểm, vì giảm giá tính trên cả đơn chứ không theo từng món).
SELECT c.name AS nhom_mon,
       count(DISTINCT o.id) AS so_don,
       sum(oi.quantity) AS so_ly,
       sum(oi.line_total) AS doanh_thu
FROM orders o
JOIN order_items oi ON oi.order_id = o.id
JOIN products p ON p.id = oi.product_id
JOIN categories c ON c.id = p.category_id
WHERE o.status <> 'cancelled'
  AND o.created_at >= date_trunc('day', now() AT TIME ZONE 'Asia/Ho_Chi_Minh') AT TIME ZONE 'Asia/Ho_Chi_Minh'
  AND o.created_at <  (date_trunc('day', now() AT TIME ZONE 'Asia/Ho_Chi_Minh') + interval '1 day') AT TIME ZONE 'Asia/Ho_Chi_Minh'
GROUP BY c.id, c.name, c.sort_order
ORDER BY doanh_thu DESC, c.sort_order;

-- 2. Năm món bán nhiều ly nhất trong 7 ngày qua (không tính đơn đã hủy), chỉ kể món bán được từ 5 ly trở lên.
SELECT p.name AS mon,
       sum(oi.quantity) AS so_ly,
       sum(oi.line_total) AS doanh_thu
FROM orders o
JOIN order_items oi ON oi.order_id = o.id
JOIN products p ON p.id = oi.product_id
WHERE o.status <> 'cancelled'
  AND o.created_at >= now() - interval '7 days'
GROUP BY p.id, p.name
HAVING sum(oi.quantity) >= 5
ORDER BY so_ly DESC, doanh_thu DESC
LIMIT 5;

-- 3. Đơn khách đã đặt mà quán chưa nhận pha (trạng thái placed, schema không có "pending") đã chờ hơn 10 phút.
SELECT o.order_code AS ma_don,
       u.email AS khach,
       o.created_at AT TIME ZONE 'Asia/Ho_Chi_Minh' AS dat_luc_gio_vn,
       o.pickup_at AT TIME ZONE 'Asia/Ho_Chi_Minh' AS hen_lay_gio_vn,
       date_trunc('minute', now() - o.created_at) AS da_cho,
       o.total AS tong_tien
FROM orders o
JOIN users u ON u.id = o.user_id
WHERE o.status = 'placed'
  AND o.created_at < now() - interval '10 minutes'
ORDER BY o.created_at;

-- 4. Khách (tài khoản còn dùng) chưa đặt đơn nào, kể cả đơn đã hủy cũng tính là đã đặt.
SELECT u.id,
       u.email AS khach,
       u.created_at AT TIME ZONE 'Asia/Ho_Chi_Minh' AS tao_tai_khoan_gio_vn
FROM users u
WHERE u.role = 'customer'
  AND u.deleted_at IS NULL
  AND NOT EXISTS (SELECT 1 FROM orders o WHERE o.user_id = u.id)
ORDER BY u.created_at;
