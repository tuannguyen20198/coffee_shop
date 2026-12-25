-- Quán cơm: kho nguyên liệu, định mức, giá vốn và chi phí.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE ingredients (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL UNIQUE,
  unit text NOT NULL,
  stock numeric(14,3) NOT NULL DEFAULT 0,          -- được âm: bán vẫn chạy khi chưa kịp nhập kho
  low_stock numeric(14,3) NOT NULL DEFAULT 0 CHECK (low_stock >= 0),
  unit_cost int NOT NULL DEFAULT 0 CHECK (unit_cost >= 0)  -- giá nhập gần nhất, đồng / đơn vị
);
CREATE TABLE stock_moves (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  ingredient_id bigint NOT NULL REFERENCES ingredients ON DELETE RESTRICT,
  kind text NOT NULL CHECK (kind IN ('in','out','adjust','sale','return')),
  quantity numeric(14,3) NOT NULL,                  -- phần thay đổi tồn kho (âm = giảm)
  unit_price int CHECK (unit_price >= 0),
  order_id bigint REFERENCES pos_orders ON DELETE RESTRICT,
  note text,
  created_by bigint NOT NULL REFERENCES users ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX stock_moves_ingredient_idx ON stock_moves (ingredient_id, created_at);
CREATE INDEX stock_moves_order_idx ON stock_moves (order_id);
CREATE TABLE recipe_items (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  product_id bigint REFERENCES products ON DELETE CASCADE,
  topping_id bigint REFERENCES toppings ON DELETE CASCADE,
  ingredient_id bigint NOT NULL REFERENCES ingredients ON DELETE CASCADE,
  quantity numeric(14,3) NOT NULL CHECK (quantity > 0),
  CHECK ((product_id IS NULL) <> (topping_id IS NULL))
);
CREATE TABLE expenses (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  category text NOT NULL CHECK (category IN ('ingredient','electric','water','rent','salary','packaging','other')),
  amount int NOT NULL CHECK (amount > 0),
  note text,
  spent_on date NOT NULL,
  created_by bigint NOT NULL REFERENCES users ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE pos_orders ADD COLUMN cogs int NOT NULL DEFAULT 0;
COMMIT;
