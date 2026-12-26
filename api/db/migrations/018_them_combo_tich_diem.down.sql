\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE pos_settings DROP COLUMN loyalty_enabled;
DROP INDEX pos_orders_customer_phone_idx;
ALTER TABLE pos_orders DROP COLUMN points_used;
ALTER TABLE pos_order_items DROP COLUMN parts, DROP COLUMN points;
ALTER TABLE products DROP COLUMN earns_point;
DROP TABLE pos_combo_items;
COMMIT;
