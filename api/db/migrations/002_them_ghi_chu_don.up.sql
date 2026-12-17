-- 002 (lên): thêm cột orders.note — ghi chú của khách cho đơn, ví dụ "ít ngọt giúp em".
--
-- Lần phát hành này CHỈ thêm cột cho phép rỗng (NULL), không mặc định, không bắt buộc:
-- app bản cũ không gửi note thì server ghi NULL, đơn vẫn tạo được như trước.
-- Thêm cột rỗng không có mặc định chỉ sửa danh mục bảng, không viết lại các dòng đang có.
--
-- Hai bước sau để dành cho các lần phát hành SAU, mỗi bước một migration riêng:
--   Phát hành kế tiếp (migration 003, điền giá trị cũ): server bản mới luôn ghi note,
--     khách không gửi thì ghi chuỗi rỗng ''. Chỉ khi mọi máy chủ đã chạy bản này mới chạy
--     UPDATE orders SET note = '' WHERE note IS NULL  (bảng lớn thì chia lô theo id).
--   Phát hành sau nữa (migration 004, đặt bắt buộc): khi đã chắc không còn dòng NULL và
--     không còn bản server nào ghi NULL: ALTER COLUMN note SET DEFAULT '', rồi SET NOT NULL.
--     Bảng lớn: thêm CHECK (note IS NOT NULL) NOT VALID, VALIDATE riêng, rồi mới SET NOT NULL
--     để khỏi khóa bảng lâu. App bản cũ vẫn đặt được vì server (hoặc DEFAULT) điền ''.
\set ON_ERROR_STOP 1
BEGIN;

ALTER TABLE orders ADD COLUMN note text;

COMMIT;
