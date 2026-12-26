-- Số suất mỗi ngày của món. NULL: không giới hạn. Số đã bán tính từ đơn trong ngày, không lưu riêng.
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE products ADD COLUMN daily_limit int CHECK (daily_limit >= 0);
CREATE INDEX pos_order_items_product_added_idx ON pos_order_items (product_id, added_at);
COMMIT;
