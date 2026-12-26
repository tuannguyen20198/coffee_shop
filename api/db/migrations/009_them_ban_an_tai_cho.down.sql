-- Còn đơn theo bàn thì đặt lại ràng buộc source sẽ báo lỗi và không đổi gì: tự xử lý các đơn đó trước.
\set ON_ERROR_STOP 1
BEGIN;
DROP TABLE pos_removed_items;
ALTER TABLE pos_order_items DROP COLUMN served, DROP COLUMN batch_id;
ALTER TABLE pos_orders
  DROP COLUMN table_id,
  DROP CONSTRAINT pos_orders_source_check,
  ADD CONSTRAINT pos_orders_source_check CHECK (source IN ('counter','online'));
DROP TABLE pos_tables;
COMMIT;
