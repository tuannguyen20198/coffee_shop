-- Chốt ca thấy đủ tiền mặt, chuyển khoản, ghi nợ. Ca đã chốt trước đây để trống.
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE pos_shifts
  ADD COLUMN transfer_sales int,
  ADD COLUMN debt_sales int,
  ADD COLUMN debt_repaid_cash int,
  ADD COLUMN debt_repaid_transfer int,
  ADD COLUMN counted_transfer int CHECK (counted_transfer >= 0);  -- đọc tay trong app ngân hàng
ALTER TABLE pos_activity
  DROP CONSTRAINT pos_activity_kind_check,
  ADD CONSTRAINT pos_activity_kind_check CHECK (kind IN ('price','menu','discount','staff','settings','debt','stock','shift'));
COMMIT;
