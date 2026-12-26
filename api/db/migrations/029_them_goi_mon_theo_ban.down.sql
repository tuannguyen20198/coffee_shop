\set ON_ERROR_STOP 1
BEGIN;
DROP TABLE pos_table_requests;
ALTER TABLE pos_tables DROP COLUMN qr_token;
COMMIT;
