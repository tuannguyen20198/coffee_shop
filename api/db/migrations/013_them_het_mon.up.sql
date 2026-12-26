-- Báo hết món trong ngày: ghi ngày báo hết; sang ngày khác (giờ Việt Nam) món tự bán lại.
\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE products ADD COLUMN sold_out_on date;
COMMIT;
