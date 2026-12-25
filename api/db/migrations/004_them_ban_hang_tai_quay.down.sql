-- XÓA toàn bộ đơn tại quầy và topping. Sao lưu trước khi chạy.
\set ON_ERROR_STOP 1
BEGIN;
DROP TABLE pos_order_items;
DROP TABLE pos_orders;
DROP TABLE toppings;
COMMIT;
