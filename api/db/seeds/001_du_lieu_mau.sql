-- Dữ liệu mẫu cho CàPhê Go (chỉ dùng trên máy lập trình).
-- Mỗi lần chạy: XÓA SẠCH dữ liệu của cả 12 bảng, đánh số lại từ 1, rồi nạp lại từ đầu.
-- Chạy lại bao nhiêu lần cũng ra đúng một bộ dữ liệu. Lệnh chạy: xem README.md.
-- Cần đã nạp api/db/schema.sql trước.
--
-- Ngày giờ tính theo ngày hôm nay ở Việt Nam (đơn đang chờ nằm trong hôm nay,
-- voucher còn hạn luôn còn hạn), nên số dòng và số tiền giống hệt nhau mỗi lần,
-- chỉ ngày giờ dời theo ngày chạy.
--
-- Luật điểm dùng ở đây là [ĐOÁN], chờ chủ quán chốt:
--   mỗi 10.000đ tổng tiền của đơn đã nhận được 1 điểm; 1 điểm giảm 1.000đ.
-- Bảng users chưa có cột tên, nên "Lan" và "Bảo" chỉ thể hiện qua email.

\set ON_ERROR_STOP 1
BEGIN;

-- Làm sạch: xóa dữ liệu cả 12 bảng, đánh số lại từ 1.
TRUNCATE users, otp_codes, refresh_tokens, categories, products, product_options,
         orders, order_items, vouchers, point_history, devices, notifications
  RESTART IDENTITY CASCADE;

-- Hàm phụ, chỉ sống trong phiên này (pg_temp), không để lại gì trong database.
-- vn(lệch_ngày, giờ): giờ Việt Nam của hôm nay + lệch_ngày, đổi ra timestamptz.
CREATE FUNCTION pg_temp.vn(day_offset int, t time) RETURNS timestamptz LANGUAGE sql AS $$
  SELECT (((now() AT TIME ZONE 'Asia/Ho_Chi_Minh')::date + day_offset) + t) AT TIME ZONE 'Asia/Ho_Chi_Minh'
$$;
CREATE FUNCTION pg_temp.uid(p_email text) RETURNS bigint LANGUAGE sql AS $$
  SELECT id FROM users WHERE email = p_email
$$;
CREATE FUNCTION pg_temp.pid(p_name text) RETURNS bigint LANGUAGE sql AS $$
  SELECT id FROM products WHERE name = p_name
$$;
CREATE FUNCTION pg_temp.oid_(p_code text) RETURNS bigint LANGUAGE sql AS $$
  SELECT id FROM orders WHERE order_code = p_code
$$;
CREATE FUNCTION pg_temp.vid(p_code text) RETURNS bigint LANGUAGE sql AS $$
  SELECT id FROM vouchers WHERE code = p_code
$$;
-- Chép lại các tùy chọn đã chọn (số riêng, nhóm, tên, tiền cộng thêm) lúc bán.
CREATE FUNCTION pg_temp.opts(p_product text, p_names text[]) RETURNS jsonb LANGUAGE sql AS $$
  SELECT coalesce(jsonb_agg(jsonb_build_object(
           'option_id', o.id, 'group', o.option_group, 'name', o.name, 'price_delta', o.price_delta)
         ORDER BY o.id), '[]'::jsonb)
  FROM product_options o
  WHERE o.product_id = pg_temp.pid(p_product) AND o.name = ANY (p_names)
$$;

-- ── Người dùng: 1 chủ quán, 1 nhân viên, 2 khách ─────────────────────────────
INSERT INTO users (email, role, created_at) VALUES
  ('chu.quan@example.com',  'owner',    pg_temp.vn(-60, '08:00')),
  ('nhan.vien@example.com', 'staff',    pg_temp.vn(-60, '08:05')),
  ('lan@example.com',       'customer', pg_temp.vn(-10, '19:20')),  -- Lan: có 5 đơn
  ('bao@example.com',       'customer', pg_temp.vn(-1,  '21:10'));  -- Bảo: chưa có đơn nào

-- Chủ quán và nhân viên thuộc quán đầu tiên (database đã chạy migration 026).
DO $$ BEGIN
  IF to_regclass('public.shop_members') IS NOT NULL THEN
    INSERT INTO shop_members (shop_id, user_id, role) SELECT 1, id, role FROM users WHERE role IN ('owner','staff');
  END IF;
END $$;

-- ── Nhóm món ────────────────────────────────────────────────────────────────
INSERT INTO categories (name, sort_order) VALUES
  ('Cà phê', 1), ('Trà', 2), ('Đá xay', 3), ('Bánh', 4);

-- ── 20 món, 5 món mỗi nhóm. Giá gốc = giá size M ───────────────────────────
INSERT INTO products (category_id, name, description, base_price, is_hidden, sort_order)
SELECT c.id, v.name, v.description, v.base_price, v.is_hidden, v.sort_order
FROM (VALUES
  ('Cà phê', 'Cà phê đen đá',   'Cà phê phin Robusta, đậm vị.',            25000, false, 1),
  ('Cà phê', 'Cà phê sữa đá',   'Cà phê phin với sữa đặc.',                29000, false, 2),
  ('Cà phê', 'Bạc xỉu',         'Nhiều sữa, ít cà phê.',                   32000, false, 3),
  ('Cà phê', 'Cà phê muối',     'Lớp kem muối béo nhẹ.',                   35000, false, 4),
  -- Món tên rất dài: để thử giao diện có bị tràn chữ không.
  ('Cà phê', 'Cà phê muối kem phô mai Đà Lạt rắc hạt điều rang bơ, ít ngọt, phiên bản mùa đông đặc biệt chỉ có tại CàPhê Go',
             'Món mùa đông, số lượng có hạn.',                             45000, false, 5),
  ('Trà',    'Trà đào cam sả',  'Đào ngâm, cam vàng, sả tươi.',            35000, false, 1),
  -- Món đang hết hàng (tạm ẩn): khách không thấy, đặt thì server từ chối.
  ('Trà',    'Trà vải',         'Vải thiều ngâm, trà xanh nhài.',          35000, true,  2),
  ('Trà',    'Trà sen vàng',    'Trà ô long, hạt sen, kem sữa.',           39000, false, 3),
  ('Trà',    'Trà ô long sữa',  'Ô long rang, sữa tươi.',                  37000, false, 4),
  ('Trà',    'Trà tắc mật ong', 'Tắc tươi, mật ong rừng.',                 29000, false, 5),
  ('Đá xay', 'Matcha đá xay',   'Matcha Nhật, sữa tươi, kem.',             45000, false, 1),
  ('Đá xay', 'Sô-cô-la đá xay', 'Sô-cô-la đậm, kem tươi.',                 45000, false, 2),
  ('Đá xay', 'Cà phê đá xay',   'Cà phê phin xay cùng đá.',                42000, false, 3),
  ('Đá xay', 'Dâu tằm đá xay',  'Dâu tằm Đà Lạt, sữa chua.',               45000, false, 4),
  ('Đá xay', 'Bánh quy đá xay', 'Bánh quy sô-cô-la xay cùng sữa.',         49000, false, 5),
  ('Bánh',   'Bánh mì que pa-tê',        'Giòn, nóng.',                    15000, false, 1),
  ('Bánh',   'Bánh sừng bò bơ',          'Bơ Pháp, nướng mỗi sáng.',       25000, false, 2),
  ('Bánh',   'Bánh bông lan trứng muối', 'Trứng muối, chà bông, sốt bơ.',  29000, false, 3),
  ('Bánh',   'Bánh tiramisu',            'Mascarpone, cà phê, ca cao.',    35000, false, 4),
  ('Bánh',   'Bánh chuối nướng',         'Chuối sứ, nước cốt dừa.',        22000, false, 5)
) AS v(category, name, description, base_price, is_hidden, sort_order)
JOIN categories c ON c.name = v.category
ORDER BY c.sort_order, v.sort_order;

-- ── Tùy chọn: mỗi đồ uống (15 món) có size M/L, 3 mức đá, 3 mức đường. Bánh không có.
INSERT INTO product_options (product_id, option_group, name, price_delta, is_default, sort_order)
SELECT p.id, o.option_group, o.name, o.price_delta, o.is_default, o.sort_order
FROM products p
JOIN categories c ON c.id = p.category_id
CROSS JOIN (VALUES
  ('size',  'M',                 0,     true,  1),
  ('size',  'L',                 10000, false, 2),
  ('ice',   'Không đá',          0,     false, 1),
  ('ice',   'Ít đá',             0,     false, 2),
  ('ice',   'Đá bình thường',    0,     true,  3),
  ('sugar', 'Không đường',       0,     false, 1),
  ('sugar', 'Ít đường',          0,     false, 2),
  ('sugar', 'Đường bình thường', 0,     true,  3)
) AS o(option_group, name, price_delta, is_default, sort_order)
WHERE c.name <> 'Bánh'
ORDER BY p.id, o.option_group, o.sort_order;

-- ── 3 voucher ───────────────────────────────────────────────────────────────
INSERT INTO vouchers (code, discount_type, discount_value, max_discount, min_order_amount,
                      starts_at, ends_at, max_uses, max_uses_per_customer, is_active, created_by, created_at)
VALUES
  -- Còn hạn, còn lượt: 100 lượt, mới dùng 1 (đơn CPG-0004).
  ('GIAM20K',  'amount',  20000, NULL,  50000, pg_temp.vn(-30, '00:00'), pg_temp.vn(90, '23:59'),
   100, 3, true, pg_temp.uid('chu.quan@example.com'), pg_temp.vn(-30, '08:00')),
  -- Hết hạn từ hôm qua, chưa ai dùng.
  ('HETHAN10', 'percent', 10,    15000, NULL,  pg_temp.vn(-60, '00:00'), pg_temp.vn(-1, '23:59'),
   NULL, 1, true, pg_temp.uid('chu.quan@example.com'), pg_temp.vn(-60, '08:10')),
  -- Còn hạn nhưng hết lượt: chỉ có 1 lượt, đã dùng ở đơn CPG-0001.
  ('HETLUOT',  'amount',  10000, NULL,  NULL,  pg_temp.vn(-30, '00:00'), pg_temp.vn(60, '23:59'),
   1, 1, true, pg_temp.uid('chu.quan@example.com'), pg_temp.vn(-30, '08:20'));

-- ── 5 đơn của Lan, đủ 5 trạng thái ──────────────────────────────────────────
-- Tổng = tạm tính − giảm voucher − giảm điểm. Tạm tính = tổng các dòng món bên dưới.
INSERT INTO orders (order_code, user_id, request_id, status, pickup_at, payment_method,
                    payment_deadline, paid_at, voucher_id, voucher_code,
                    subtotal, voucher_discount, points_used, points_discount, total,
                    picked_up_at, picked_up_by, cancelled_at, cancel_reason, created_at, updated_at)
VALUES
  -- CPG-0001 · đã nhận · 3 ngày trước · tiền mặt · voucher HETLUOT
  -- 2 × Bạc xỉu L (42.000) + 1 × Bánh sừng bò bơ (25.000) = 109.000 − 10.000 = 99.000
  ('CPG-0001', pg_temp.uid('lan@example.com'), 'mau-0001', 'picked_up', pg_temp.vn(-3, '07:30'), 'cash',
   NULL, pg_temp.vn(-3, '07:32'), pg_temp.vid('HETLUOT'), 'HETLUOT',
   109000, 10000, 0, 0, 99000,
   pg_temp.vn(-3, '07:32'), pg_temp.uid('nhan.vien@example.com'), NULL, NULL,
   pg_temp.vn(-3, '06:50'), pg_temp.vn(-3, '07:32')),
  -- CPG-0002 · đã hủy · 2 ngày trước · VietQR quá 15 phút chưa trả
  -- 1 × Matcha đá xay M (45.000) = 45.000
  ('CPG-0002', pg_temp.uid('lan@example.com'), 'mau-0002', 'cancelled', pg_temp.vn(-2, '12:30'), 'vietqr',
   pg_temp.vn(-2, '12:15'), NULL, NULL, NULL,
   45000, 0, 0, 0, 45000,
   NULL, NULL, pg_temp.vn(-2, '12:15'), 'payment_timeout',
   pg_temp.vn(-2, '12:00'), pg_temp.vn(-2, '12:15')),
  -- CPG-0003 · xong · hôm nay · tiền mặt · dùng 5 điểm (−5.000)
  -- 1 × Cà phê sữa đá M (29.000) + 1 × Bánh mì que pa-tê (15.000) = 44.000 − 5.000 = 39.000
  ('CPG-0003', pg_temp.uid('lan@example.com'), 'mau-0003', 'ready', pg_temp.vn(0, '07:30'), 'cash',
   NULL, NULL, NULL, NULL,
   44000, 0, 5, 5000, 39000,
   NULL, NULL, NULL, NULL,
   pg_temp.vn(0, '06:40'), pg_temp.vn(0, '07:20')),
  -- CPG-0004 · đang pha · hôm nay · VietQR đã trả · voucher GIAM20K
  -- 2 × Trà đào cam sả L (45.000) = 90.000 − 20.000 = 70.000
  ('CPG-0004', pg_temp.uid('lan@example.com'), 'mau-0004', 'preparing', pg_temp.vn(0, '07:45'), 'vietqr',
   pg_temp.vn(0, '07:05'), pg_temp.vn(0, '06:53'), pg_temp.vid('GIAM20K'), 'GIAM20K',
   90000, 20000, 0, 0, 70000,
   NULL, NULL, NULL, NULL,
   pg_temp.vn(0, '06:50'), pg_temp.vn(0, '07:25')),
  -- CPG-0005 · đã đặt · hôm nay · tiền mặt
  -- 1 × món tên dài M (45.000) + 1 × Cà phê đen đá L (35.000) = 80.000
  ('CPG-0005', pg_temp.uid('lan@example.com'), 'mau-0005', 'placed', pg_temp.vn(0, '08:00'), 'cash',
   NULL, NULL, NULL, NULL,
   80000, 0, 0, 0, 80000,
   NULL, NULL, NULL, NULL,
   pg_temp.vn(0, '07:00'), pg_temp.vn(0, '07:00'));

-- ── Dòng món: tên, giá gốc, tùy chọn, giá 1 ly được CHÉP LẠI lúc bán ───────
INSERT INTO order_items (order_id, product_id, product_name, base_price, options, unit_price, quantity, line_total)
VALUES
  (pg_temp.oid_('CPG-0001'), pg_temp.pid('Bạc xỉu'), 'Bạc xỉu', 32000,
   pg_temp.opts('Bạc xỉu', ARRAY['L', 'Đá bình thường', 'Đường bình thường']), 42000, 2, 84000),
  (pg_temp.oid_('CPG-0001'), pg_temp.pid('Bánh sừng bò bơ'), 'Bánh sừng bò bơ', 25000,
   '[]', 25000, 1, 25000),
  (pg_temp.oid_('CPG-0002'), pg_temp.pid('Matcha đá xay'), 'Matcha đá xay', 45000,
   pg_temp.opts('Matcha đá xay', ARRAY['M', 'Ít đá', 'Ít đường']), 45000, 1, 45000),
  (pg_temp.oid_('CPG-0003'), pg_temp.pid('Cà phê sữa đá'), 'Cà phê sữa đá', 29000,
   pg_temp.opts('Cà phê sữa đá', ARRAY['M', 'Đá bình thường', 'Ít đường']), 29000, 1, 29000),
  (pg_temp.oid_('CPG-0003'), pg_temp.pid('Bánh mì que pa-tê'), 'Bánh mì que pa-tê', 15000,
   '[]', 15000, 1, 15000),
  (pg_temp.oid_('CPG-0004'), pg_temp.pid('Trà đào cam sả'), 'Trà đào cam sả', 35000,
   pg_temp.opts('Trà đào cam sả', ARRAY['L', 'Ít đá', 'Đường bình thường']), 45000, 2, 90000),
  (pg_temp.oid_('CPG-0005'),
   pg_temp.pid('Cà phê muối kem phô mai Đà Lạt rắc hạt điều rang bơ, ít ngọt, phiên bản mùa đông đặc biệt chỉ có tại CàPhê Go'),
   'Cà phê muối kem phô mai Đà Lạt rắc hạt điều rang bơ, ít ngọt, phiên bản mùa đông đặc biệt chỉ có tại CàPhê Go', 45000,
   pg_temp.opts('Cà phê muối kem phô mai Đà Lạt rắc hạt điều rang bơ, ít ngọt, phiên bản mùa đông đặc biệt chỉ có tại CàPhê Go',
                ARRAY['M', 'Đá bình thường', 'Không đường']), 45000, 1, 45000),
  (pg_temp.oid_('CPG-0005'), pg_temp.pid('Cà phê đen đá'), 'Cà phê đen đá', 25000,
   pg_temp.opts('Cà phê đen đá', ARRAY['L', 'Đá bình thường', 'Không đường']), 35000, 1, 35000);

-- ── Sổ điểm của Lan: +9 (đơn CPG-0001, 99.000đ), −5 (dùng ở CPG-0003) → còn 4 ─
-- Bảo chưa có đơn nên không có dòng điểm nào (0 điểm).
INSERT INTO point_history (user_id, order_id, points_change, balance_after, reason, created_at) VALUES
  (pg_temp.uid('lan@example.com'), pg_temp.oid_('CPG-0001'),  9, 9, 'earn',  pg_temp.vn(-3, '07:32')),
  (pg_temp.uid('lan@example.com'), pg_temp.oid_('CPG-0003'), -5, 4, 'spend', pg_temp.vn(0,  '06:40'));

-- ── Điện thoại và thông báo của Lan ─────────────────────────────────────────
-- push_token ở đây là chuỗi giả, không gửi được tin thật.
INSERT INTO devices (user_id, platform, push_token, last_seen_at, created_at) VALUES
  (pg_temp.uid('lan@example.com'), 'ios', 'mau-push-token-lan-iphone', pg_temp.vn(0, '07:20'), pg_temp.vn(-10, '19:21'));

INSERT INTO notifications (user_id, order_id, type, title, body, sent_at, read_at, created_at) VALUES
  (pg_temp.uid('lan@example.com'), pg_temp.oid_('CPG-0002'), 'order_cancelled', 'Đơn đã hủy',
   'Đơn CPG-0002 đã hủy vì quá 15 phút chưa chuyển khoản.',
   pg_temp.vn(-2, '12:15'), pg_temp.vn(-2, '12:40'), pg_temp.vn(-2, '12:15')),
  (pg_temp.uid('lan@example.com'), pg_temp.oid_('CPG-0003'), 'order_ready', 'Món đã xong',
   'Đơn CPG-0003 đã xong, mời bạn tới quầy lấy.',
   pg_temp.vn(0, '07:20'), NULL, pg_temp.vn(0, '07:20'));

COMMIT;
