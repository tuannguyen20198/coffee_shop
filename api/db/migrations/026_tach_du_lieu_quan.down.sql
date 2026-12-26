\set ON_ERROR_STOP 1
BEGIN;
DO $$
DECLARE f record; t text;
BEGIN
  -- Vai trò quay về cột users.role (chỉ đúng khi còn một quán; 025 down kiểm điều đó).
  UPDATE users u SET role = coalesce((SELECT role FROM shop_members m WHERE m.user_id = u.id AND m.shop_id = 1), 'customer');
  FOR t IN SELECT tablename FROM pg_policies WHERE schemaname = 'public' AND policyname = 'shop_isolation'
  LOOP
    EXECUTE format('DROP POLICY shop_isolation ON %I', t);
    EXECUTE format('ALTER TABLE %I DISABLE ROW LEVEL SECURITY', t);
  END LOOP;
  FOR f IN
    SELECT c.conname, c.conrelid::regclass AS child, c.confrelid::regclass AS parent, a.attname AS col,
           CASE c.confdeltype WHEN 'c' THEN 'CASCADE' WHEN 'r' THEN 'RESTRICT' ELSE 'NO ACTION' END AS on_delete
      FROM pg_constraint c
      JOIN pg_attribute a ON a.attrelid = c.conrelid AND a.attnum = c.conkey[2]
     WHERE c.contype = 'f' AND cardinality(c.conkey) = 2 AND c.connamespace = 'public'::regnamespace
  LOOP
    EXECUTE format('ALTER TABLE %s DROP CONSTRAINT %I, ADD CONSTRAINT %I FOREIGN KEY (%I) REFERENCES %s (id) ON DELETE %s',
                   f.child, f.conname, f.conname, f.col, f.parent, f.on_delete);
  END LOOP;
  FOR f IN SELECT conrelid::regclass AS child, conname FROM pg_constraint WHERE conname LIKE '%\_shop\_id\_id\_key'
  LOOP
    EXECUTE format('ALTER TABLE %s DROP CONSTRAINT %I', f.child, f.conname);
  END LOOP;
END $$;
DROP TABLE shop_members;
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON TABLES FROM caphego_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON SEQUENCES FROM caphego_app;
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM caphego_app;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM caphego_app;
REVOKE USAGE ON SCHEMA public FROM caphego_app;
COMMIT;
