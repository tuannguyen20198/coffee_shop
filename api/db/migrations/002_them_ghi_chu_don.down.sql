-- 002 (xuống): bỏ cột orders.note, trả bảng orders về đúng như trước migration 002.
-- CẢNH BÁO: mọi ghi chú khách đã nhập sẽ mất hẳn. Cần giữ thì sao lưu cột note trước khi chạy.
\set ON_ERROR_STOP 1
BEGIN;

ALTER TABLE orders DROP COLUMN note;

COMMIT;
