-- Chỉ quay lại được khi còn đúng một quán, để không trộn dữ liệu của nhiều quán.
\set ON_ERROR_STOP 1
BEGIN;
DO $$ BEGIN
  IF (SELECT count(*) FROM shops) > 1 THEN RAISE EXCEPTION 'Đã có hơn một quán, không quay lại được'; END IF;
END $$;
ALTER TABLE toppings DROP CONSTRAINT toppings_name_key, ADD CONSTRAINT toppings_name_key UNIQUE (name);
ALTER TABLE ingredients DROP CONSTRAINT ingredients_name_key, ADD CONSTRAINT ingredients_name_key UNIQUE (name);
ALTER TABLE pos_tables DROP CONSTRAINT pos_tables_name_key, ADD CONSTRAINT pos_tables_name_key UNIQUE (name);
ALTER TABLE pos_delivery_zones DROP CONSTRAINT pos_delivery_zones_name_key, ADD CONSTRAINT pos_delivery_zones_name_key UNIQUE (name);
ALTER TABLE pos_suppliers DROP CONSTRAINT pos_suppliers_name_key, ADD CONSTRAINT pos_suppliers_name_key UNIQUE (name);
ALTER TABLE pos_orders DROP CONSTRAINT pos_orders_order_code_key, ADD CONSTRAINT pos_orders_order_code_key UNIQUE (order_code);
ALTER TABLE pos_orders DROP CONSTRAINT pos_orders_request_id_key, ADD CONSTRAINT pos_orders_request_id_key UNIQUE (request_id);
ALTER TABLE pos_debt_payments DROP CONSTRAINT pos_debt_payments_request_id_key, ADD CONSTRAINT pos_debt_payments_request_id_key UNIQUE (request_id);
ALTER TABLE pos_purchases DROP CONSTRAINT pos_purchases_request_id_key, ADD CONSTRAINT pos_purchases_request_id_key UNIQUE (request_id);
ALTER TABLE pos_supplier_payments DROP CONSTRAINT pos_supplier_payments_request_id_key, ADD CONSTRAINT pos_supplier_payments_request_id_key UNIQUE (request_id);
ALTER TABLE pos_customers DROP CONSTRAINT pos_customers_pkey, ADD PRIMARY KEY (phone);
ALTER TABLE pos_permissions DROP CONSTRAINT pos_permissions_pkey, ADD PRIMARY KEY (user_id, permission);
ALTER TABLE pos_settings DROP CONSTRAINT pos_settings_pkey,
  ADD COLUMN id int NOT NULL DEFAULT 1 CONSTRAINT pos_settings_id_check CHECK (id = 1),
  ADD CONSTRAINT pos_settings_pkey PRIMARY KEY (id);
DROP INDEX pos_discounts_code_key;
CREATE UNIQUE INDEX pos_discounts_code_key ON pos_discounts (upper(code));
DROP INDEX pos_shifts_open_idx;
CREATE UNIQUE INDEX pos_shifts_open_idx ON pos_shifts ((true)) WHERE closed_at IS NULL;
DROP INDEX pos_attendance_open_idx;
CREATE UNIQUE INDEX pos_attendance_open_idx ON pos_attendance (user_id) WHERE clock_out IS NULL;
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'categories',
    'products',
    'product_options',
    'toppings',
    'ingredients',
    'recipe_items',
    'stock_moves',
    'expenses',
    'pos_activity',
    'pos_attendance',
    'pos_combo_items',
    'pos_customers',
    'pos_debt_payments',
    'pos_delivery_zones',
    'pos_discounts',
    'pos_order_items',
    'pos_orders',
    'pos_permissions',
    'pos_purchase_items',
    'pos_purchases',
    'pos_removed_items',
    'pos_settings',
    'pos_shifts',
    'pos_supplier_payments',
    'pos_suppliers',
    'pos_tables'
  ] LOOP
    EXECUTE format('ALTER TABLE %I DROP COLUMN shop_id', t);
  END LOOP;
END $$;
DROP TABLE shops;
COMMIT;
