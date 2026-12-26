-- Nhà cung cấp, phiếu nhập hàng và trả nợ. Công nợ tính từ phiếu trừ lần trả, không lưu riêng.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE pos_suppliers (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL UNIQUE,
  phone text,
  note text,
  is_hidden boolean NOT NULL DEFAULT false
);
CREATE TABLE pos_purchases (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  request_id text NOT NULL UNIQUE,
  supplier_id bigint REFERENCES pos_suppliers ON DELETE RESTRICT,
  purchased_on date NOT NULL,
  total int NOT NULL CHECK (total >= 0),
  note text,
  created_by bigint NOT NULL REFERENCES users ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  cancelled_at timestamptz,
  cancelled_by bigint REFERENCES users ON DELETE RESTRICT,
  cancel_reason text
);
CREATE TABLE pos_purchase_items (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  purchase_id bigint NOT NULL REFERENCES pos_purchases ON DELETE RESTRICT,
  ingredient_id bigint NOT NULL REFERENCES ingredients ON DELETE RESTRICT,
  quantity numeric(14,3) NOT NULL CHECK (quantity > 0),
  unit_price int NOT NULL CHECK (unit_price >= 0),
  line_total int NOT NULL CHECK (line_total >= 0)
);
CREATE INDEX pos_purchase_items_purchase_idx ON pos_purchase_items (purchase_id);
-- method 'drawer': tiền mặt lấy từ ngăn kéo (trừ vào ca). 'cash': tiền mặt ngoài ngăn kéo.
CREATE TABLE pos_supplier_payments (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  request_id text NOT NULL UNIQUE,
  supplier_id bigint REFERENCES pos_suppliers ON DELETE RESTRICT,
  purchase_id bigint REFERENCES pos_purchases ON DELETE RESTRICT,  -- trả ngay lúc nhập
  amount int NOT NULL CHECK (amount > 0),
  method text NOT NULL CHECK (method IN ('drawer','cash','vietqr')),
  created_by bigint NOT NULL REFERENCES users ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  voided_at timestamptz                                            -- phiếu kèm theo bị hủy
);
CREATE INDEX pos_supplier_payments_supplier_idx ON pos_supplier_payments (supplier_id);
ALTER TABLE stock_moves ADD COLUMN purchase_id bigint REFERENCES pos_purchases ON DELETE RESTRICT;
ALTER TABLE pos_shifts ADD COLUMN supplier_cash int;               -- trả nhà cung cấp từ ngăn kéo
COMMIT;
