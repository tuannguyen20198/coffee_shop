\set ON_ERROR_STOP 1
BEGIN;
DROP INDEX pos_order_items_product_added_idx;
ALTER TABLE products DROP COLUMN daily_limit;
COMMIT;
