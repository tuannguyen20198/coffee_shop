-- Ăn tại quán theo bàn: đơn của bàn mở (status 'pending') tới khi thu tiền.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE pos_tables (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL UNIQUE,
  is_hidden boolean NOT NULL DEFAULT false
);
INSERT INTO pos_tables (name) SELECT 'Bàn ' || n FROM generate_series(1, 10) n;
ALTER TABLE pos_orders
  DROP CONSTRAINT pos_orders_source_check,
  ADD CONSTRAINT pos_orders_source_check CHECK (source IN ('counter','online','table')),
  ADD COLUMN table_id bigint REFERENCES pos_tables ON DELETE RESTRICT;
-- Mỗi bàn chỉ có một đơn đang mở.
CREATE UNIQUE INDEX pos_orders_open_table_idx ON pos_orders (table_id) WHERE status = 'pending';
ALTER TABLE pos_order_items
  ADD COLUMN served boolean NOT NULL DEFAULT false,
  ADD COLUMN batch_id text;   -- mỗi lần gửi món một mã, gửi lại không bị cộng đôi
-- Món đã gọi rồi bị bỏ: giữ dấu vết ai bỏ.
CREATE TABLE pos_removed_items (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  order_id bigint NOT NULL REFERENCES pos_orders ON DELETE RESTRICT,
  product_name text NOT NULL,
  quantity int NOT NULL,
  line_total int NOT NULL,
  served boolean NOT NULL,
  removed_by bigint NOT NULL,
  removed_at timestamptz NOT NULL DEFAULT now()
);
COMMIT;
