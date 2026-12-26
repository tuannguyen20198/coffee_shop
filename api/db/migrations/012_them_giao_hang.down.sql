\set ON_ERROR_STOP 1
BEGIN;
UPDATE pos_orders SET progress = 'ready' WHERE progress = 'delivering';
ALTER TABLE pos_orders
  DROP CONSTRAINT pos_orders_progress_check,
  ADD CONSTRAINT pos_orders_progress_check CHECK (progress IN ('new','preparing','ready')),
  DROP COLUMN delivery_address,
  DROP COLUMN delivery_fee;
ALTER TABLE pos_settings DROP COLUMN delivery_enabled, DROP COLUMN delivery_fee, DROP COLUMN free_delivery_from;
COMMIT;
