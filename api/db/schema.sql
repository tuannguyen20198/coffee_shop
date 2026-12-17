-- Cấu trúc 12 bảng của CàPhê Go, theo docs/erd.md.
-- Chạy MỘT lần trên database trống (lệnh ở README.md). Bảng đã có thì báo lỗi và không đổi gì.
-- Tiền: số nguyên đồng. Giờ: timestamptz (kèm múi giờ).
-- Trạng thái đơn [ĐOÁN, chờ chủ quán chốt]: placed (đã đặt), preparing (đang pha),
--   ready (xong), picked_up (đã nhận), cancelled (đã hủy).
\set ON_ERROR_STOP 1
BEGIN;

CREATE TABLE users (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT users_pkey PRIMARY KEY,
  email text,
  role text NOT NULL CONSTRAINT users_role_check CHECK (role IN ('customer','staff','owner')),
  created_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz,
  CONSTRAINT users_email_deleted_check CHECK ((email IS NULL) = (deleted_at IS NOT NULL))
);
CREATE UNIQUE INDEX users_email_key ON users (lower(email));

CREATE TABLE otp_codes (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT otp_codes_pkey PRIMARY KEY,
  email text NOT NULL,
  code_hash text NOT NULL,
  expires_at timestamptz NOT NULL,
  attempt_count int NOT NULL DEFAULT 0 CONSTRAINT otp_codes_attempt_count_check CHECK (attempt_count >= 0),
  used_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE refresh_tokens (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT refresh_tokens_pkey PRIMARY KEY,
  user_id bigint NOT NULL CONSTRAINT refresh_tokens_user_id_fkey REFERENCES users ON DELETE CASCADE,
  token_hash text NOT NULL CONSTRAINT refresh_tokens_token_hash_key UNIQUE,
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE categories (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT categories_pkey PRIMARY KEY,
  name text NOT NULL,
  sort_order int NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE products (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT products_pkey PRIMARY KEY,
  category_id bigint NOT NULL CONSTRAINT products_category_id_fkey REFERENCES categories ON DELETE RESTRICT,
  name text NOT NULL,
  description text,
  image_url text,
  base_price int NOT NULL CONSTRAINT products_base_price_check CHECK (base_price >= 0),
  is_hidden boolean NOT NULL DEFAULT false,
  sort_order int NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE product_options (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT product_options_pkey PRIMARY KEY,
  product_id bigint NOT NULL CONSTRAINT product_options_product_id_fkey REFERENCES products ON DELETE CASCADE,
  option_group text NOT NULL CONSTRAINT product_options_option_group_check CHECK (option_group IN ('size','ice','sugar')),
  name text NOT NULL,
  price_delta int NOT NULL DEFAULT 0 CONSTRAINT product_options_price_delta_check CHECK (price_delta >= 0),
  is_default boolean NOT NULL DEFAULT false,
  is_hidden boolean NOT NULL DEFAULT false,
  sort_order int NOT NULL DEFAULT 0
);

CREATE TABLE vouchers (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT vouchers_pkey PRIMARY KEY,
  code text NOT NULL,
  discount_type text NOT NULL CONSTRAINT vouchers_discount_type_check CHECK (discount_type IN ('amount','percent')),
  discount_value int NOT NULL CONSTRAINT vouchers_discount_value_check CHECK (discount_value > 0),
  max_discount int,
  min_order_amount int,
  starts_at timestamptz NOT NULL,
  ends_at timestamptz NOT NULL,
  max_uses int,
  max_uses_per_customer int,
  is_active boolean NOT NULL DEFAULT true,
  created_by bigint NOT NULL CONSTRAINT vouchers_created_by_fkey REFERENCES users ON DELETE RESTRICT,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT vouchers_dates_check CHECK (ends_at > starts_at)
);
CREATE UNIQUE INDEX vouchers_code_key ON vouchers (upper(code));

CREATE TABLE orders (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT orders_pkey PRIMARY KEY,
  order_code text NOT NULL CONSTRAINT orders_order_code_key UNIQUE,
  user_id bigint NOT NULL CONSTRAINT orders_user_id_fkey REFERENCES users ON DELETE RESTRICT,
  request_id text NOT NULL,
  status text NOT NULL CONSTRAINT orders_status_check
    CHECK (status IN ('placed','preparing','ready','picked_up','cancelled')),
  pickup_at timestamptz NOT NULL,
  payment_method text NOT NULL CONSTRAINT orders_payment_method_check CHECK (payment_method IN ('cash','vietqr')),
  payment_deadline timestamptz,
  paid_at timestamptz,
  voucher_id bigint CONSTRAINT orders_voucher_id_fkey REFERENCES vouchers ON DELETE RESTRICT,
  voucher_code text,
  subtotal int NOT NULL CONSTRAINT orders_subtotal_check CHECK (subtotal >= 0),
  voucher_discount int NOT NULL DEFAULT 0 CONSTRAINT orders_voucher_discount_check CHECK (voucher_discount >= 0),
  points_used int NOT NULL DEFAULT 0 CONSTRAINT orders_points_used_check CHECK (points_used >= 0),
  points_discount int NOT NULL DEFAULT 0 CONSTRAINT orders_points_discount_check CHECK (points_discount >= 0),
  total int NOT NULL CONSTRAINT orders_total_check CHECK (total >= 0),
  picked_up_at timestamptz,
  picked_up_by bigint CONSTRAINT orders_picked_up_by_fkey REFERENCES users ON DELETE RESTRICT,
  cancelled_at timestamptz,
  cancel_reason text CONSTRAINT orders_cancel_reason_check CHECK (cancel_reason IN ('customer','payment_timeout')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT orders_request_id_key UNIQUE (user_id, request_id),
  CONSTRAINT orders_total_matches_check CHECK (total = subtotal - voucher_discount - points_discount),
  CONSTRAINT orders_payment_deadline_check CHECK ((payment_method = 'vietqr') = (payment_deadline IS NOT NULL)),
  CONSTRAINT orders_cancelled_check CHECK ((status = 'cancelled') = (cancelled_at IS NOT NULL)),
  CONSTRAINT orders_picked_up_check CHECK ((status = 'picked_up') = (picked_up_at IS NOT NULL))
);

CREATE TABLE order_items (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT order_items_pkey PRIMARY KEY,
  order_id bigint NOT NULL CONSTRAINT order_items_order_id_fkey REFERENCES orders ON DELETE RESTRICT,
  product_id bigint NOT NULL CONSTRAINT order_items_product_id_fkey REFERENCES products ON DELETE RESTRICT,
  product_name text NOT NULL,
  base_price int NOT NULL CONSTRAINT order_items_base_price_check CHECK (base_price >= 0),
  options jsonb NOT NULL DEFAULT '[]',
  unit_price int NOT NULL CONSTRAINT order_items_unit_price_check CHECK (unit_price >= 0),
  quantity int NOT NULL CONSTRAINT order_items_quantity_check CHECK (quantity >= 1),
  line_total int NOT NULL,
  CONSTRAINT order_items_line_total_check CHECK (line_total = unit_price * quantity)
);

CREATE TABLE point_history (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT point_history_pkey PRIMARY KEY,
  user_id bigint NOT NULL CONSTRAINT point_history_user_id_fkey REFERENCES users ON DELETE RESTRICT,
  order_id bigint CONSTRAINT point_history_order_id_fkey REFERENCES orders ON DELETE RESTRICT,
  points_change int NOT NULL CONSTRAINT point_history_points_change_check CHECK (points_change <> 0),
  balance_after int NOT NULL CONSTRAINT point_history_balance_after_check CHECK (balance_after >= 0),
  reason text NOT NULL CONSTRAINT point_history_reason_check CHECK (reason IN ('earn','spend','refund','adjust')),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE devices (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT devices_pkey PRIMARY KEY,
  user_id bigint NOT NULL CONSTRAINT devices_user_id_fkey REFERENCES users ON DELETE CASCADE,
  platform text NOT NULL CONSTRAINT devices_platform_check CHECK (platform IN ('ios','android')),
  push_token text NOT NULL CONSTRAINT devices_push_token_key UNIQUE,
  last_seen_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE notifications (
  id bigint GENERATED ALWAYS AS IDENTITY CONSTRAINT notifications_pkey PRIMARY KEY,
  user_id bigint NOT NULL CONSTRAINT notifications_user_id_fkey REFERENCES users ON DELETE CASCADE,
  order_id bigint CONSTRAINT notifications_order_id_fkey REFERENCES orders ON DELETE RESTRICT,
  type text NOT NULL,
  title text NOT NULL,
  body text NOT NULL,
  sent_at timestamptz,
  read_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

COMMIT;
