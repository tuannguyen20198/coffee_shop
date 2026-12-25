-- XÓA kho, định mức, chi phí. Sao lưu trước khi chạy.
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE pos_orders DROP COLUMN cogs;
DROP TABLE expenses;
DROP TABLE recipe_items;
DROP TABLE stock_moves;
DROP TABLE ingredients;
COMMIT;
