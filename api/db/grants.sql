-- Quyền của vai caphego_app (server đổi sang vai này để Row Level Security có hiệu lực).
-- Bản sao lưu không kèm quyền, nên khôi phục xong phải chạy lại file này (scripts/restore.sh tự làm).
DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'caphego_app') THEN CREATE ROLE caphego_app NOLOGIN NOBYPASSRLS; END IF;
  -- Tài khoản server nối vào phải "đổi vai" sang caphego_app được.
  IF NOT pg_has_role(current_user, 'caphego_app', 'SET') THEN EXECUTE format('GRANT caphego_app TO %I', current_user); END IF;
END $$;
GRANT USAGE ON SCHEMA public TO caphego_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO caphego_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO caphego_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO caphego_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO caphego_app;
-- Quán chỉ được đọc; thêm và khóa quán là việc của hệ thống.
REVOKE INSERT, UPDATE, DELETE ON shops FROM caphego_app;
-- Quán chỉ sửa được hồ sơ của chính mình (cùng chính sách shop_self), không đổi đường dẫn, gói, trạng thái.
GRANT UPDATE (name, address, phone, logo_url, color) ON shops TO caphego_app;
-- Dữ liệu của nền tảng: server ở vai quán chỉ được đọc (hoặc không được đụng).
DO $$ BEGIN
  IF to_regclass('public.plans') IS NOT NULL THEN
    REVOKE INSERT, UPDATE, DELETE ON plans, announcements, subscription_payments FROM caphego_app;
    REVOKE DELETE ON support_requests FROM caphego_app;
    REVOKE UPDATE ON support_requests FROM caphego_app;
    REVOKE ALL ON platform_log FROM caphego_app;
    -- Code phía quán không được tự phong Super Admin hay mở khóa tài khoản.
    REVOKE INSERT, UPDATE ON users FROM caphego_app;
    GRANT INSERT (email, role), UPDATE (email, role, deleted_at) ON users TO caphego_app;
  END IF;
END $$;
