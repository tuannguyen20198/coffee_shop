// Việc cần để ý, hiện ở đầu màn Doanh thu.
const db = require('./db');
const debts = require('./debtRepository');
const shifts = require('./shiftRepository');

async function alerts() {
  const { rows } = await db.query(
    `SELECT name, stock::float8 AS stock, unit FROM ingredients WHERE stock <= low_stock ORDER BY name`);
  const owing = (await debts.list()).filter((d) => d.balance > 0);
  const shift = await shifts.current();
  return {
    low_stock: rows,
    debtors: owing.length,
    debt_total: owing.reduce((sum, d) => sum + d.balance, 0),
    // Không kèm số tiền: người chốt ca phải đếm mà không biết trước.
    open_shift: shift ? { opened_at: shift.opened_at, opened_by: shift.opened_by_email } : null,
  };
}

module.exports = { alerts };
