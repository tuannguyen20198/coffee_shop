// Kết nối PostgreSQL (gói pg). Địa chỉ lấy từ DATABASE_URL; mọi câu SQL dùng tham số $1, $2…, không ghép chuỗi.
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

// Câu đọc lẻ, không cần giao dịch.
function query(text, params) {
  return getPool().query(text, params);
}

// Chạy `work(client)` trong một giao dịch: xong hết thì COMMIT, lỗi ở bất kỳ bước nào thì ROLLBACK.
async function withTransaction(work) {
  const client = await getPool().connect();
  try {
    await client.query('BEGIN');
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

module.exports = { query, withTransaction, close };
