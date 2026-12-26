-- Giao tận nơi cho đơn online: cài đặt phí giao, địa chỉ và phí trên đơn, thêm bước "đang giao".
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE pos_settings
  ADD COLUMN delivery_enabled boolean NOT NULL DEFAULT false,
  ADD COLUMN delivery_fee int NOT NULL DEFAULT 0 CHECK (delivery_fee >= 0),
  ADD COLUMN free_delivery_from int CHECK (free_delivery_from >= 0);   -- NULL: không miễn phí
ALTER TABLE pos_orders
  ADD COLUMN delivery_address text,                                    -- NULL: khách đến lấy
  ADD COLUMN delivery_fee int NOT NULL DEFAULT 0 CHECK (delivery_fee >= 0),
  DROP CONSTRAINT pos_orders_progress_check,
  ADD CONSTRAINT pos_orders_progress_check CHECK (progress IN ('new','preparing','ready','delivering'));
COMMIT;
