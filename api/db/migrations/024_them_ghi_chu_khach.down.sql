\set ON_ERROR_STOP 1
BEGIN;
DELETE FROM pos_activity WHERE kind = 'customer';
ALTER TABLE pos_activity
  DROP CONSTRAINT pos_activity_kind_check,
  ADD CONSTRAINT pos_activity_kind_check CHECK (kind IN ('price','menu','discount','staff','settings','debt','stock','shift'));
DROP TABLE pos_customers;
COMMIT;
