-- Chốt ca (đối soát tiền mặt) và màn hình bếp.
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE pos_orders
  ADD COLUMN paid_at timestamptz,
  ADD COLUMN kitchen_done_at timestamptz;          -- chỉ dùng cho đơn mang về bán tại quầy
ALTER TABLE pos_order_items ADD COLUMN added_at timestamptz NOT NULL DEFAULT now();
UPDATE pos_orders SET paid_at = created_at WHERE status = 'paid' OR (source = 'counter' AND status = 'cancelled');
UPDATE pos_orders SET kitchen_done_at = created_at WHERE source = 'counter';

-- Lúc thu tiền được ghi ở một chỗ cho mọi đường bán (quầy, bàn, online).
CREATE FUNCTION pos_orders_set_paid_at() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.status = 'paid' AND NEW.paid_at IS NULL THEN NEW.paid_at := now(); END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER pos_orders_paid_at BEFORE INSERT OR UPDATE ON pos_orders
  FOR EACH ROW EXECUTE FUNCTION pos_orders_set_paid_at();

CREATE TABLE pos_shifts (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  opened_at timestamptz NOT NULL DEFAULT now(),
  opened_by bigint NOT NULL,
  opening_cash int NOT NULL CHECK (opening_cash >= 0),
  closed_at timestamptz,
  closed_by bigint,
  cash_sales int,
  refunds int,
  paid_out int CHECK (paid_out >= 0),
  expected_cash int,
  counted_cash int CHECK (counted_cash >= 0),
  note text
);
-- Cả quán chỉ có một ca đang mở.
CREATE UNIQUE INDEX pos_shifts_open_idx ON pos_shifts ((true)) WHERE closed_at IS NULL;
COMMIT;
