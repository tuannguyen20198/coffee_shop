-- Giá vốn theo giá bình quân; hao hụt tính theo giá lúc xảy ra. Đơn đã bán không tính lại.
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE ingredients ADD COLUMN avg_cost numeric(14,4) NOT NULL DEFAULT 0 CHECK (avg_cost >= 0);
UPDATE ingredients SET avg_cost = unit_cost;
ALTER TABLE stock_moves ADD COLUMN cost numeric(14,4);  -- giá một đơn vị lúc ghi; dòng cũ để trống
COMMIT;
