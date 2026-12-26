-- SaaS giai đoạn 3: thông tin lúc đăng ký và hồ sơ quán.
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE shops
  ADD COLUMN owner_name text,
  ADD COLUMN plan text NOT NULL DEFAULT 'free' CHECK (plan IN ('free','pro','business'));
UPDATE shops SET plan = 'business' WHERE id = 1; -- quán đầu tiên giữ đủ chức năng đang dùng

-- Ai cũng đọc được tên, logo của quán; chỉ sửa được dòng của quán đang chọn.
ALTER TABLE shops ENABLE ROW LEVEL SECURITY;
CREATE POLICY shop_public ON shops FOR SELECT USING (true);
CREATE POLICY shop_self ON shops FOR UPDATE USING (id = nullif(current_setting('app.shop_id', true), '')::bigint);
-- Quán chỉ sửa được hồ sơ của chính mình (cùng chính sách shop_self), không đổi đường dẫn, gói, trạng thái.
GRANT UPDATE (name, address, phone, logo_url, color) ON shops TO caphego_app;
COMMIT;
