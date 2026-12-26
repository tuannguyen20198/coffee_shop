\set ON_ERROR_STOP 1
BEGIN;
ALTER TABLE pos_shifts DROP COLUMN supplier_cash;
ALTER TABLE stock_moves DROP COLUMN purchase_id;
DROP TABLE pos_supplier_payments, pos_purchase_items, pos_purchases, pos_suppliers;
COMMIT;
