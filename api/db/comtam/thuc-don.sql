-- Thực đơn khởi đầu của quán cơm tấm TÁM TÁM BỒNG. Chạy trên database MỚI của quán (đã có schema + migration).
-- Giá 5 món cơm chính và topping bì theo yêu cầu của quán (25/12/2026); giá khác là gợi ý, chủ quán sửa lại. Không xóa gì; database đã có nhóm món thì dừng.
\set ON_ERROR_STOP 1
BEGIN;
DO $$ BEGIN
  IF EXISTS (SELECT 1 FROM categories) THEN
    RAISE EXCEPTION 'Database đã có thực đơn, không nạp thêm. Dùng một database mới cho quán cơm.';
  END IF;
END $$;
INSERT INTO categories (name, sort_order) VALUES
  ('Cơm sườn',1),('Cơm bì',2),('Cơm chả',3),('Cơm xíu mại',4),
  ('Cơm sườn cọng',5),('Cơm thập cẩm',6),('Món ăn thêm',7),('Nước uống',8);
INSERT INTO products (category_id, name, base_price, sort_order)
SELECT c.id, v.name, v.price, v.n FROM (VALUES
  ('Cơm sườn','Cơm sườn',30000,1),('Cơm sườn','Cơm sườn bì chả',45000,2),
  ('Cơm bì','Cơm bì',22000,1),('Cơm chả','Cơm chả',27000,1),
  ('Cơm xíu mại','Cơm xíu mại',33000,1),('Cơm sườn cọng','Cơm sườn cọng',50000,1),
  ('Cơm thập cẩm','Cơm thập cẩm',55000,1),
  ('Món ăn thêm','Canh',8000,1),
  ('Nước uống','Trà đá',3000,1),('Nước uống','Nước ngọt',12000,2)
) AS v(category, name, price, n) JOIN categories c ON c.name = v.category;
INSERT INTO toppings (name, price, sort_order) VALUES
  ('Thêm bì',7000,1),('Thêm chả',10000,2),('Thêm sườn',20000,3),
  ('Thêm trứng',7000,4),('Thêm cơm',5000,5),('Thêm nước mắm',0,6);
-- Nguyên liệu theo dõi: tồn 0, chủ quán nhập kho và đặt định mức.
INSERT INTO ingredients (name, unit) VALUES
  ('Gạo','kg'),('Sườn','kg'),('Thịt','kg'),('Bì','kg'),('Chả','kg'),('Trứng','quả'),('Rau','kg'),
  ('Nước mắm','lít'),('Hộp cơm','cái'),('Muỗng','cái');
COMMIT;
