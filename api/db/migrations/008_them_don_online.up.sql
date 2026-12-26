-- Đơn khách đặt online (nhận tại quán) dùng chung bảng pos_orders: chưa thu tiền thì status = 'pending'.
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE pos_orders
  ADD COLUMN source text NOT NULL DEFAULT 'counter' CHECK (source IN ('counter','online')),
  ADD COLUMN customer_name text,
  ADD COLUMN customer_phone text,
  ADD COLUMN pickup_at timestamptz,
  ADD COLUMN progress text CHECK (progress IN ('new','preparing','ready')),
  ALTER COLUMN created_by DROP NOT NULL,
  ADD CONSTRAINT pos_orders_creator_check CHECK (source = 'online' OR created_by IS NOT NULL);
CREATE INDEX pos_orders_online_phone_idx ON pos_orders (customer_phone) WHERE source = 'online';
COMMIT;
