-- Bán tại quầy (quán cơm tấm Tám Bồng): topping, đơn tại quầy. Chỉ THÊM bảng, không đổi bảng cũ.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE toppings (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL UNIQUE,
  price int NOT NULL CHECK (price >= 0),
  is_hidden boolean NOT NULL DEFAULT false,
  sort_order int NOT NULL DEFAULT 0
);
CREATE TABLE pos_orders (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  order_code text NOT NULL UNIQUE,
  request_id text NOT NULL UNIQUE,
  created_by bigint NOT NULL REFERENCES users ON DELETE RESTRICT,
  status text NOT NULL CHECK (status IN ('pending','paid','cancelled')),
  payment_method text NOT NULL CHECK (payment_method IN ('cash','vietqr')),
  total int NOT NULL CHECK (total >= 0),
  cash_received int,
  note text,
  created_at timestamptz NOT NULL DEFAULT now(),
  cancelled_at timestamptz,
  cancelled_by bigint REFERENCES users ON DELETE RESTRICT,
  cancel_reason text,
  CHECK (payment_method <> 'cash' OR cash_received >= total),
  CHECK ((status = 'cancelled') = (cancelled_at IS NOT NULL))
);
CREATE INDEX pos_orders_created_at_idx ON pos_orders (created_at);
CREATE TABLE pos_order_items (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  order_id bigint NOT NULL REFERENCES pos_orders ON DELETE RESTRICT,
  product_id bigint NOT NULL REFERENCES products ON DELETE RESTRICT,
  product_name text NOT NULL,
  toppings jsonb NOT NULL DEFAULT '[]',
  note text,
  unit_price int NOT NULL CHECK (unit_price >= 0),
  quantity int NOT NULL CHECK (quantity >= 1),
  line_total int NOT NULL,
  CHECK (line_total = unit_price * quantity)
);
CREATE INDEX pos_order_items_order_id_idx ON pos_order_items (order_id);
COMMIT;
