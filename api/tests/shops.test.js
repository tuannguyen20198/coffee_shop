// Mọi bảng phải được xếp loại: nghiệp vụ (có shop_id) hoặc dùng chung. Bảng mới quên shop_id thì test đỏ.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const db = require('../src/repositories/db');
const { dbSkip, closeDb } = require('./helpers'); // helpers cho phép đọc ngoài request

// Tài khoản dùng chung cho mọi quán; phần còn lại là của app cà phê, không chạy ở bản SaaS.
const SHARED = ['shops', 'plans', 'announcements', 'platform_log', 'users', 'otp_codes', 'refresh_tokens',
  'orders', 'order_items', 'vouchers', 'point_history', 'devices', 'notifications', 'push_tokens'];

after(closeDb);

test('bảng nghiệp vụ nào cũng có shop_id', { skip: dbSkip }, async () => {
  const { rows } = await db.query(
    `SELECT t.table_name AS name, bool_or(c.column_name = 'shop_id') AS scoped
       FROM information_schema.tables t JOIN information_schema.columns c USING (table_schema, table_name)
      WHERE t.table_schema = 'public' AND t.table_type = 'BASE TABLE' GROUP BY 1 ORDER BY 1`);
  assert.deepEqual(rows.filter((r) => !r.scoped).map((r) => r.name), [...SHARED].sort());
});

test('tên trùng được ở hai quán, không được trong cùng một quán', { skip: dbSkip }, async () => {
  await assert.rejects(db.withTransaction(async (client) => {
    const { rows } = await client.query("INSERT INTO shops (name, slug) VALUES ('Quán thử', 'quan-thu') RETURNING id");
    const add = () => client.query("INSERT INTO pos_tables (name) VALUES ('Bàn trùng tên')");
    await add();
    await client.query("SELECT set_config('app.shop_id', $1, true)", [String(rows[0].id)]);
    await add();
    const tables = await client.query("SELECT shop_id FROM pos_tables WHERE name = 'Bàn trùng tên' ORDER BY shop_id");
    assert.deepEqual(tables.rows.map((r) => r.shop_id), [1, rows[0].id]);
    await add(); // trùng trong cùng quán → lỗi, cả giao dịch bị hủy
  }), { code: '23505' });
});

test('bảng nào có shop_id cũng bật Row Level Security', { skip: dbSkip }, async () => {
  const { rows } = await db.query(
    `SELECT c.table_name AS name FROM information_schema.columns c
      WHERE c.table_schema = 'public' AND c.column_name = 'shop_id'
        AND NOT EXISTS (SELECT 1 FROM pg_policies p JOIN pg_class k ON k.relname = p.tablename
                         WHERE p.schemaname = 'public' AND p.tablename = c.table_name AND k.relrowsecurity)`);
  assert.deepEqual(rows, []);
});
