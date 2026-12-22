-- 003 (lên): bảng push_tokens — mã điện thoại (FCM registration token) để gửi thông báo đẩy cho khách.
--
-- Mỗi điện thoại một mã; một khách có thể có nhiều điện thoại. Mã là duy nhất: cùng một điện thoại
-- đăng xuất rồi người khác đăng nhập thì mã chuyển sang người mới (server ghi đè user_id), không nhân đôi.
-- Xóa mã khi: khách bấm Đăng xuất (app gọi việc 26), Firebase báo mã không còn dùng được, khách xóa tài khoản.
-- Chỉ thêm bảng mới, không đụng bảng nào đang có: server bản cũ không biết bảng này vẫn chạy như trước.
\set ON_ERROR_STOP 1
BEGIN;

CREATE TABLE push_tokens (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT push_tokens_pkey PRIMARY KEY,
  user_id bigint NOT NULL CONSTRAINT push_tokens_user_id_fkey REFERENCES users ON DELETE CASCADE,
  platform text NOT NULL CONSTRAINT push_tokens_platform_check CHECK (platform IN ('android','ios')),
  token text NOT NULL CONSTRAINT push_tokens_token_key UNIQUE
    CONSTRAINT push_tokens_token_check CHECK (length(token) BETWEEN 1 AND 4096),
  created_at timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now()
);

-- Gửi thông báo cho chủ đơn: tìm mọi điện thoại của một khách.
CREATE INDEX push_tokens_user_id_idx ON push_tokens (user_id);

COMMIT;
