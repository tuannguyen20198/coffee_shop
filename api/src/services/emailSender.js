// Gửi mã đăng nhập. Chưa chọn hãng gửi email (docs/kien-truc.md): tạm in ra log server.
// Khi chọn hãng, chỉ thay hàm send() ở đây.
const config = require('../config');

async function send(email, code) {
  if (config.emailMode === 'console') {
    console.log(`[EMAIL] Mã đăng nhập CàPhê Go gửi ${email}: ${code}`);
    return;
  }
  throw new Error(`EMAIL_MODE "${config.emailMode}" chưa được hỗ trợ`);
}

module.exports = { send };
