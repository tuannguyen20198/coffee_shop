// Kết nối PostgreSQL (gói pg). Địa chỉ lấy từ DATABASE_URL; mọi câu SQL dùng tham số $1, $2…, không ghép chuỗi.
const { AsyncLocalStorage } = require('node:async_hooks');
const { Pool, types } = require('pg');
const config = require('../config');

// bigint (id, count) trả về dạng số thay vì chuỗi; số trong dự án này nhỏ hơn 2^53 nhiều.
types.setTypeParser(types.builtins.INT8, (value) => Number(value));

let pool;

function getPool() {
  if (!pool) {
    if (!config.databaseUrl) throw new Error('Chưa đặt DATABASE_URL trong api/.env');
    pool = new Pool({ connectionString: config.databaseUrl, max: 10 });
  }
  return pool;
}

// Ngữ cảnh quán của request đang chạy: { shopId, chosen }. Trong ngữ cảnh, mọi giao dịch đổi sang vai
// caphego_app nên Row Level Security chỉ cho thấy dữ liệu quán đó (db/migrations/026).
const context = new AsyncLocalStorage();
let unrestrictedOutsideRequests = false;

const runInShop = (store, fn) => context.run(store, fn);
const currentShop = () => context.getStore();
// Chỉ cho test và script: ngoài request thì làm việc với quyền của tài khoản nối database.
// Server không gọi hàm này, nên câu SQL nào lạc ra ngoài request sẽ không thấy dữ liệu quán nào.
const allowSystem = () => { unrestrictedOutsideRequests = true; };
const isSystem = () => !context.getStore() && unrestrictedOutsideRequests;

// Câu cần nhìn xuyên quán (tìm quán theo đường dẫn, người này thuộc quán nào). Dùng thật ít.
function system(text, params) {
  return getPool().query(text, params);
}

// Câu đọc lẻ.
function query(text, params) {
  if (isSystem()) return getPool().query(text, params);
  return withTransaction((client) => client.query(text, params));
}

// Chạy `work(client)` trong một giao dịch: xong hết thì COMMIT, lỗi ở bất kỳ bước nào thì ROLLBACK.
function withTransaction(work) {
  return transaction(work, !isSystem());
}

// Giao dịch nhìn xuyên quán, chỉ dùng để tạo quán mới (lúc đó chưa có quán nào để chọn).
const systemTransaction = (work) => transaction(work, false);

async function transaction(work, restricted) {
  const shopId = context.getStore()?.shopId ?? '';
  const client = await getPool().connect();
  try {
    await client.query('BEGIN');
    // Chỉ có hiệu lực trong giao dịch này, trả kết nối về là hết.
    if (restricted) {
      await client.query("SELECT set_config('role', 'caphego_app', true), set_config('app.shop_id', $1, true)", [String(shopId)]);
    }
    const result = await work(client);
    await client.query('COMMIT');
    return result;
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {});
    throw err;
  } finally {
    client.release();
  }
}

async function close() {
  if (pool) await pool.end();
  pool = undefined;
}

module.exports = { query, withTransaction, systemTransaction, close, system, runInShop, currentShop, allowSystem };
