-- Mã giảm giá tại quầy (quán cơm) và số tiền đã giảm trên đơn. Không đụng bảng vouchers của app cà phê.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE pos_discounts (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  code text NOT NULL,
  discount_type text NOT NULL CHECK (discount_type IN ('amount','percent')),
  discount_value int NOT NULL CHECK (discount_value > 0),
  product_id bigint REFERENCES products ON DELETE RESTRICT,
  min_total int NOT NULL DEFAULT 0 CHECK (min_total >= 0),
  starts_on date NOT NULL,
  ends_on date NOT NULL,
  from_time time,
  to_time time,
  max_uses int CHECK (max_uses >= 1),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (discount_type <> 'percent' OR discount_value <= 100),
  CHECK (ends_on >= starts_on),
  CHECK ((from_time IS NULL) = (to_time IS NULL))
);
CREATE UNIQUE INDEX pos_discounts_code_key ON pos_discounts (upper(code));
ALTER TABLE pos_orders ADD COLUMN discount_code text;
ALTER TABLE pos_orders ADD COLUMN discount int NOT NULL DEFAULT 0 CHECK (discount >= 0);
COMMIT;
