-- 003 (xuống): bỏ bảng push_tokens, trả database về đúng như trước migration 003.
-- Mất danh sách mã điện thoại: khách chỉ cần mở lại app (đã đăng nhập) là app đăng ký lại mã.
-- Chạy bản server có thông báo đẩy mà không có bảng này thì việc 25, 26 và gửi thông báo sẽ lỗi:
-- chỉ chạy "xuống" sau khi đã trả server về bản trước.
\set ON_ERROR_STOP 1
BEGIN;

DROP TABLE push_tokens;

COMMIT;
