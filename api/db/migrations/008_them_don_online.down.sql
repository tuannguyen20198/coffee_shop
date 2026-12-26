-- Đã có đơn online thì bước đặt lại NOT NULL sẽ báo lỗi và không đổi gì: tự xử lý các đơn đó trước.
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE pos_orders
  DROP CONSTRAINT pos_orders_creator_check,
  ALTER COLUMN created_by SET NOT NULL,
  DROP COLUMN source, DROP COLUMN customer_name, DROP COLUMN customer_phone,
  DROP COLUMN pickup_at, DROP COLUMN progress;
COMMIT;
