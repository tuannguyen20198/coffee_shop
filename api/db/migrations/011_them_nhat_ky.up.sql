-- Nhật ký hoạt động của quán cơm: đổi giá, thực đơn, mã giảm giá, nhân viên, cài đặt.
-- Hủy đơn và bỏ món đã có dấu vết sẵn (pos_orders, pos_removed_items) nên không ghi lại ở đây.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE pos_activity (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  at timestamptz NOT NULL DEFAULT now(),
  user_id bigint NOT NULL,
  kind text NOT NULL CHECK (kind IN ('price','menu','discount','staff','settings')),
  message text NOT NULL
);
CREATE INDEX pos_activity_at_idx ON pos_activity (at);
COMMIT;
