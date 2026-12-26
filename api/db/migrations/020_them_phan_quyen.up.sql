-- Quyền của từng nhân viên theo chức năng. Chủ quán luôn đủ quyền, không cần dòng nào.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE pos_permissions (
  user_id bigint NOT NULL REFERENCES users ON DELETE CASCADE,
  permission text NOT NULL,
  PRIMARY KEY (user_id, permission)
);
-- Nhân viên đang có giữ nguyên những việc họ làm được trước đây.
INSERT INTO pos_permissions (user_id, permission)
  SELECT u.id, p FROM users u,
    unnest(ARRAY['sell','tables','online','kitchen','shift','debt_sell','debt_collect']) p
   WHERE u.role = 'staff';
COMMIT;
