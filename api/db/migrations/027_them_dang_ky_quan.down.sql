\set ON_ERROR_STOP 1
BEGIN;
REVOKE UPDATE (name, address, phone, logo_url, color) ON shops FROM caphego_app;
DROP POLICY shop_public ON shops;
DROP POLICY shop_self ON shops;
ALTER TABLE shops DISABLE ROW LEVEL SECURITY, DROP COLUMN owner_name, DROP COLUMN plan;
COMMIT;
