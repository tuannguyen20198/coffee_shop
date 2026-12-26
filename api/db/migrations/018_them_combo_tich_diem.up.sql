-- Combo: một món giá riêng gồm các món khác. Đơn lưu thành phần lúc bán (parts) để kho, số suất, bếp tính đúng.
-- Tích điểm: mỗi phần cơm 1 điểm theo số điện thoại; số dư tính từ đơn, không lưu riêng.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE pos_combo_items (
  combo_id bigint NOT NULL REFERENCES products ON DELETE CASCADE,
  product_id bigint NOT NULL REFERENCES products ON DELETE RESTRICT,
  quantity int NOT NULL CHECK (quantity BETWEEN 1 AND 20),
  PRIMARY KEY (combo_id, product_id),
  CHECK (combo_id <> product_id)
);
ALTER TABLE products ADD COLUMN earns_point boolean NOT NULL DEFAULT false;
-- Món trong các nhóm tên bắt đầu bằng "Cơm" là phần cơm; chủ quán đổi được ở Quản lý thực đơn.
UPDATE products SET earns_point = true WHERE category_id IN (SELECT id FROM categories WHERE name ILIKE 'cơm%');
ALTER TABLE pos_order_items
  ADD COLUMN parts jsonb NOT NULL DEFAULT '[]',                 -- [{product_id, name, quantity}] cho một suất combo
  ADD COLUMN points int NOT NULL DEFAULT 0 CHECK (points >= 0); -- điểm của một suất
ALTER TABLE pos_orders ADD COLUMN points_used int NOT NULL DEFAULT 0 CHECK (points_used >= 0);
CREATE INDEX pos_orders_customer_phone_idx ON pos_orders (customer_phone) WHERE customer_phone IS NOT NULL;
ALTER TABLE pos_settings ADD COLUMN loyalty_enabled boolean NOT NULL DEFAULT false;
COMMIT;
