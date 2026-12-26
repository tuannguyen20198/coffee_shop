\set ON_ERROR_STOP 1
BEGIN;
GRANT INSERT, UPDATE ON users TO caphego_app;
DROP TABLE platform_log, announcements, support_requests, subscription_payments, plans;
ALTER TABLE shops DROP COLUMN paid_until;
ALTER TABLE users DROP COLUMN is_super_admin, DROP COLUMN blocked_at;
COMMIT;
