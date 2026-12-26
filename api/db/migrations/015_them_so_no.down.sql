-- Chỉ chạy được khi chưa có đơn bán nợ.
\set ON_ERROR_STOP 1
BEGIN;
DELETE FROM pos_activity WHERE kind = 'debt';
ALTER TABLE pos_activity
  DROP CONSTRAINT pos_activity_kind_check,
  ADD CONSTRAINT pos_activity_kind_check CHECK (kind IN ('price','menu','discount','staff','settings'));
DROP TABLE pos_debt_payments;
DROP INDEX pos_orders_debt_idx;
ALTER TABLE pos_orders
  DROP CONSTRAINT pos_orders_debtor_check,
  DROP CONSTRAINT pos_orders_payment_method_check,
  ADD CONSTRAINT pos_orders_payment_method_check CHECK (payment_method IN ('cash','vietqr'));
COMMIT;
