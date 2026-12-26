\set ON_ERROR_STOP 1
BEGIN;
DELETE FROM pos_activity WHERE kind = 'stock';
ALTER TABLE pos_activity
  DROP COLUMN entity, DROP COLUMN entity_id, DROP COLUMN before, DROP COLUMN after,
  DROP CONSTRAINT pos_activity_kind_check,
  ADD CONSTRAINT pos_activity_kind_check CHECK (kind IN ('price','menu','discount','staff','settings','debt'));
COMMIT;
