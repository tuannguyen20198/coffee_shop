-- Quán cơm: cài đặt chung (giờ mở cửa, nhận đơn online, ảnh QR). Chỉ một dòng; chưa lưu lần nào thì chưa có dòng.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE pos_settings (
  id int PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  open_time time NOT NULL,
  close_time time NOT NULL,
  online_mode text NOT NULL CHECK (online_mode IN ('auto','open','closed')),
  qr_image_url text,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (open_time < close_time)
);
COMMIT;
