\set ON_ERROR_STOP 1
BEGIN;
DROP TABLE pos_shifts;
DROP TRIGGER pos_orders_paid_at ON pos_orders;
DROP FUNCTION pos_orders_set_paid_at();
ALTER TABLE pos_order_items DROP COLUMN added_at;
ALTER TABLE pos_orders DROP COLUMN paid_at, DROP COLUMN kitchen_done_at;
COMMIT;
