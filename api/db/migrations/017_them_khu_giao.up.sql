-- Giao theo khu vực: còn khu đang dùng thì khách phải chọn khu và trả phí của khu; không có khu nào thì phí đồng giá.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE pos_delivery_zones (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL UNIQUE,
  fee int NOT NULL CHECK (fee >= 0),
  is_hidden boolean NOT NULL DEFAULT false
);
ALTER TABLE pos_orders ADD COLUMN delivery_zone text;   -- tên khu lúc đặt
COMMIT;
