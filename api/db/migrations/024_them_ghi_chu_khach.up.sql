-- Tên và ghi chú do chủ quán đặt cho một số điện thoại. Số liệu mua vẫn tính từ đơn.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE pos_customers (
  phone text PRIMARY KEY,
  name text,
  note text,
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE pos_activity
  DROP CONSTRAINT pos_activity_kind_check,
  ADD CONSTRAINT pos_activity_kind_check
    CHECK (kind IN ('price','menu','discount','staff','settings','debt','stock','shift','customer'));
COMMIT;
