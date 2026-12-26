\set ON_ERROR_STOP 1
BEGIN;
DELETE FROM pos_activity WHERE kind = 'shift';
ALTER TABLE pos_activity
  DROP CONSTRAINT pos_activity_kind_check,
  ADD CONSTRAINT pos_activity_kind_check CHECK (kind IN ('price','menu','discount','staff','settings','debt','stock'));
ALTER TABLE pos_shifts
  DROP COLUMN transfer_sales, DROP COLUMN debt_sales, DROP COLUMN debt_repaid_cash,
  DROP COLUMN debt_repaid_transfer, DROP COLUMN counted_transfer;
COMMIT;
