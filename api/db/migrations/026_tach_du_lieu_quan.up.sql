-- SaaS giai đoạn 2: thành viên quán, khóa ngoại trong cùng quán, Row Level Security.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE shop_members (
  shop_id bigint NOT NULL DEFAULT coalesce(nullif(current_setting('app.shop_id', true), '')::bigint, 1) REFERENCES shops (id),
  user_id bigint NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('owner','staff')),
  PRIMARY KEY (shop_id, user_id)
);
CREATE INDEX shop_members_user_idx ON shop_members (user_id);
INSERT INTO shop_members (shop_id, user_id, role)
  SELECT 1, id, role FROM users WHERE role IN ('owner','staff') AND deleted_at IS NULL;

-- Bảng nghiệp vụ trỏ tới nhau bằng (shop_id, id): đơn quán này không trỏ được tới món quán khác.
-- (Kiểm khóa ngoại không đi qua Row Level Security nên phải chặn bằng khóa ghép.)
DO $$
DECLARE f record;
BEGIN
  FOR f IN
    SELECT c.conname, c.conrelid::regclass AS child, c.confrelid::regclass AS parent, a.attname AS col,
           CASE c.confdeltype WHEN 'c' THEN 'CASCADE' WHEN 'r' THEN 'RESTRICT' ELSE 'NO ACTION' END AS on_delete
      FROM pg_constraint c
      JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1]
     WHERE c.contype = 'f' AND cardinality(c.conkey) = 1 AND c.confrelid <> 'shops'::regclass
       AND EXISTS (SELECT 1 FROM pg_attribute WHERE attrelid = c.conrelid AND attname = 'shop_id')
       AND EXISTS (SELECT 1 FROM pg_attribute WHERE attrelid = c.confrelid AND attname = 'shop_id')
  LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conrelid = f.parent AND conname = f.parent::text || '_shop_id_id_key') THEN
      EXECUTE format('ALTER TABLE %s ADD CONSTRAINT %I UNIQUE (shop_id, id)', f.parent, f.parent::text || '_shop_id_id_key');
    END IF;
    EXECUTE format('ALTER TABLE %s DROP CONSTRAINT %I, ADD CONSTRAINT %I FOREIGN KEY (shop_id, %I) REFERENCES %s (shop_id, id) ON DELETE %s',
                   f.child, f.conname, f.conname, f.col, f.parent, f.on_delete);
  END LOOP;
END $$;

-- Chỉ thấy và chỉ ghi được dòng của quán đang chọn; chưa chọn quán thì không thấy gì.
DO $$
DECLARE t text;
BEGIN
  FOR t IN SELECT table_name FROM information_schema.columns WHERE table_schema = 'public' AND column_name = 'shop_id'
  LOOP
    EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('CREATE POLICY shop_isolation ON %I
      USING (shop_id = nullif(current_setting(''app.shop_id'', true), '''')::bigint)', t);
  END LOOP;
END $$;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'caphego_app') THEN CREATE ROLE caphego_app NOLOGIN NOBYPASSRLS; END IF;
  -- Tài khoản server nối vào phải "đổi vai" sang caphego_app được.
  IF NOT pg_has_role(current_user, 'caphego_app', 'SET') THEN EXECUTE format('GRANT caphego_app TO %I', current_user); END IF;
END $$;
GRANT USAGE ON SCHEMA public TO caphego_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO caphego_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO caphego_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO caphego_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT USAGE, SELECT ON SEQUENCES TO caphego_app;
-- Quán chỉ được đọc; thêm và khóa quán là việc của hệ thống.
REVOKE INSERT, UPDATE, DELETE ON shops FROM caphego_app;
COMMIT;
