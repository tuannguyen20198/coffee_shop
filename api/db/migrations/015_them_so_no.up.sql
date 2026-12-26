-- Sổ nợ khách quen. Đơn bán nợ: status 'paid' (đã bán, tính doanh thu), payment_method 'debt'.
-- Số còn nợ tính từ đơn nợ chưa hủy trừ các lần trả, không lưu riêng.
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE pos_orders
  DROP CONSTRAINT pos_orders_payment_method_check,
  ADD CONSTRAINT pos_orders_payment_method_check CHECK (payment_method IN ('cash','vietqr','debt')),
  ADD CONSTRAINT pos_orders_debtor_check CHECK (payment_method <> 'debt' OR (customer_phone IS NOT NULL AND customer_name IS NOT NULL));
CREATE INDEX pos_orders_debt_idx ON pos_orders (customer_phone) WHERE payment_method = 'debt';
CREATE TABLE pos_debt_payments (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  request_id text NOT NULL UNIQUE,
  phone text NOT NULL,
  amount int NOT NULL CHECK (amount > 0),
  method text NOT NULL CHECK (method IN ('cash','vietqr')),
  created_by bigint NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX pos_debt_payments_phone_idx ON pos_debt_payments (phone);
ALTER TABLE pos_activity
  DROP CONSTRAINT pos_activity_kind_check,
  ADD CONSTRAINT pos_activity_kind_check CHECK (kind IN ('price','menu','discount','staff','settings','debt'));
COMMIT;
