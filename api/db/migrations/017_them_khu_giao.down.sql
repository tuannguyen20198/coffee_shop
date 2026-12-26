\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE pos_orders DROP COLUMN delivery_zone;
DROP TABLE pos_delivery_zones;
COMMIT;
