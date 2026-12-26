-- Chấm công: mỗi dòng một lượt vào ca / ra ca của một người.
\set ON_ERROR_STOP 1
BEGIN;
CREATE TABLE pos_attendance (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id bigint NOT NULL REFERENCES users ON DELETE RESTRICT,
  clock_in timestamptz NOT NULL DEFAULT now(),
  clock_out timestamptz CHECK (clock_out >= clock_in)
);
-- Mỗi người chỉ có một lượt đang mở.
CREATE UNIQUE INDEX pos_attendance_open_idx ON pos_attendance (user_id) WHERE clock_out IS NULL;
CREATE INDEX pos_attendance_clock_in_idx ON pos_attendance (clock_in);
COMMIT;
