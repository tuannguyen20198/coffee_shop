-- Xóa mã giảm giá và cột giảm giá của đơn tại quầy. Sao lưu trước khi chạy.
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE pos_orders DROP COLUMN discount;
ALTER TABLE pos_orders DROP COLUMN discount_code;
DROP TABLE pos_discounts;
COMMIT;
