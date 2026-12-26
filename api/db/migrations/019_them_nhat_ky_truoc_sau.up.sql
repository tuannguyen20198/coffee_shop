-- Nhật ký lưu dữ liệu trước và sau khi sửa. Dòng cũ giữ nguyên (các cột mới để trống).
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE pos_activity
  ADD COLUMN entity text,
  ADD COLUMN entity_id text,
  ADD COLUMN before jsonb,
  ADD COLUMN after jsonb,
  DROP CONSTRAINT pos_activity_kind_check,
  ADD CONSTRAINT pos_activity_kind_check CHECK (kind IN ('price','menu','discount','staff','settings','debt','stock'));
COMMIT;
