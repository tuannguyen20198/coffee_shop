// Gửi mã đăng nhập. Mọi thông tin gửi đọc từ biến môi trường (config.js), không ghi trong mã.
// EMAIL_MODE=smtp gửi thật qua SMTP (src/du-lieu/gui-email.js); EMAIL_MODE=file ghi vào hộp thư giả.
// Không bao giờ ghi mã ra log (console), kể cả khi gửi lỗi.
const fs = require('node:fs/promises');
const path = require('node:path');
const config = require('../config');
const guiEmail = require('../du-lieu/gui-email');

// EMAIL_MODE=file: mỗi thư là một file trong hộp thư giả, chỉ chủ máy đọc được (quyền 600).
// Đây là hộp thư thay cho email thật khi phát triển, không phải nhật ký server.
async function writeToMailbox(email, code) {
  if (process.env.NODE_ENV === 'production') {
    throw new Error('EMAIL_MODE=file chỉ dùng khi phát triển, không dùng trên máy chủ thật');
  }
  await fs.mkdir(config.emailMailboxDir, { recursive: true, mode: 0o700 });
  const stamp = new Date().toISOString().replace(/[:.]/g, '-');
  const file = path.join(config.emailMailboxDir, `${stamp}_${email.replace(/[^a-z0-9@._-]/gi, '_')}.txt`);
  const minutes = Math.round(config.otpTtlSeconds / 60);
  const body = [
    `From: ${config.emailFrom}`,
    `To: ${email}`,
    'Subject: Mã đăng nhập CàPhê Go',
    '',
    `Mã đăng nhập của bạn: ${code}`,
    `Mã dùng được ${minutes} phút. Đừng đưa mã này cho ai.`,
    '',
  ].join('\n');
  await fs.writeFile(file, body, { mode: 0o600, flag: 'wx' });
}

async function send(email, code) {
  if (config.emailMode === 'smtp') {
    return guiEmail.sendLoginCode(email, code, Math.round(config.otpTtlSeconds / 60));
  }
  if (config.emailMode === 'file') return writeToMailbox(email, code);
  throw new Error(`EMAIL_MODE "${config.emailMode}" chưa được hỗ trợ (chỉ có "smtp" hoặc "file")`);
}

module.exports = { send };
