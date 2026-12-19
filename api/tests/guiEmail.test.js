// Gửi thư qua SMTP (src/du-lieu/gui-email.js), thử với máy chủ SMTP giả chạy trên máy, không gửi thư thật.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const net = require('node:net');
const { sendMail, sendLoginCode, readSmtpConfig, buildMessage } = require('../src/du-lieu/gui-email');

// Máy chủ SMTP giả: ghi lại mọi lệnh và nội dung thư. `ext` là các khả năng nó báo ở EHLO.
async function fakeSmtp(t, { ext = ['AUTH PLAIN LOGIN'], authOk = true } = {}) {
  const log = { commands: [], data: '' };
  const server = net.createServer((sock) => {
    let buf = '';
    let inData = false;
    let loginStep = 0; // AUTH LOGIN: 1 = chờ tên, 2 = chờ mật khẩu
    sock.write('220 smtp.gia ESMTP\r\n');
    sock.on('data', (chunk) => {
      buf += chunk.toString('utf8');
      let at;
      while ((at = buf.indexOf('\r\n')) >= 0) {
        const line = buf.slice(0, at);
        buf = buf.slice(at + 2);
        if (inData) {
          if (line === '.') { inData = false; sock.write('250 2.0.0 OK queued\r\n'); } else log.data += `${line}\r\n`;
          continue;
        }
        log.commands.push(line);
        if (loginStep > 0) {
          loginStep = loginStep === 1 ? 2 : 0;
          sock.write(loginStep === 2 ? '334 UGFzc3dvcmQ6\r\n' : authOk ? '235 2.7.0 Accepted\r\n' : '535 5.7.8 Rejected\r\n');
          continue;
        }
        const verb = line.split(' ')[0].toUpperCase();
        if (verb === 'EHLO') sock.write(['250-smtp.gia', ...ext.map((e) => `250-${e}`), '250 8BITMIME', ''].join('\r\n'));
        else if (line === 'AUTH LOGIN') { loginStep = 1; sock.write('334 VXNlcm5hbWU6\r\n'); }
        else if (verb === 'AUTH') sock.write(authOk ? '235 2.7.0 Accepted\r\n' : '535 5.7.8 Username and Password not accepted\r\n');
        else if (verb === 'MAIL' || verb === 'RCPT') sock.write('250 OK\r\n');
        else if (verb === 'DATA') { inData = true; sock.write('354 Go ahead\r\n'); }
        else if (verb === 'QUIT') { sock.write('221 Bye\r\n'); sock.end(); }
        else sock.write('502 Unknown\r\n');
      }
    });
  });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  t.after(() => server.close());
  const env = {
    SMTP_HOST: '127.0.0.1', SMTP_PORT: String(server.address().port), SMTP_SECURE: 'false',
    SMTP_USER: 'quan@gmail.com', SMTP_PASS: 'abcd efgh ijkl mnop', SMTP_FROM: 'CàPhê Go <quan@gmail.com>',
  };
  return { log, env };
}

const decodeBody = (data) => Buffer.from(data.split('\r\n\r\n')[1].replace(/\r\n/g, ''), 'base64').toString('utf8');

test('readSmtpConfig: đọc đủ biến, báo thiếu biến nào (không in giá trị)', () => {
  const env = { SMTP_HOST: 'smtp.gmail.com', SMTP_PORT: '465', SMTP_USER: 'a@gmail.com', SMTP_PASS: 'bi-mat', SMTP_FROM: 'a@gmail.com' };
  assert.equal(readSmtpConfig(env).secure, true, 'cổng 465 mặc định mã hóa ngay');
  assert.equal(readSmtpConfig({ ...env, SMTP_PORT: '587' }).secure, false, 'cổng 587 dùng STARTTLS');
  assert.equal(readSmtpConfig({ ...env, SMTP_SECURE: 'false' }).secure, false);
  assert.deepEqual(readSmtpConfig({ ...env, SMTP_FROM: 'CàPhê Go <a@gmail.com>' }).from, { name: 'CàPhê Go', address: 'a@gmail.com' });
  assert.throws(() => readSmtpConfig({ SMTP_HOST: 'x', SMTP_PASS: 'bi-mat' }), (err) => {
    assert.equal(err.message, 'Thiếu biến môi trường SMTP: SMTP_PORT, SMTP_USER, SMTP_FROM');
    return true;
  });
  assert.throws(() => readSmtpConfig({ ...env, SMTP_SECURE: 'co' }), /SMTP_SECURE/);
  assert.throws(() => readSmtpConfig({ ...env, SMTP_PORT: 'abc' }), /SMTP_PORT/);
  assert.throws(() => readSmtpConfig({ ...env, SMTP_FROM: 'khong phai email' }), /SMTP_FROM/);
});

test('buildMessage: tiêu đề có dấu được mã hóa, thân thư base64 UTF-8', () => {
  const msg = buildMessage({ from: { name: 'CàPhê Go', address: 'quan@gmail.com' }, to: 'khach@example.com', subject: 'Mã đăng nhập', text: 'Mã: 012345' });
  assert.match(msg, /^From: =\?UTF-8\?B\?[A-Za-z0-9+/=]+\?= <quan@gmail\.com>\r\n/);
  assert.match(msg, /\r\nSubject: =\?UTF-8\?B\?/);
  assert.match(msg, /\r\nContent-Type: text\/plain; charset=UTF-8\r\n/);
  assert.equal(decodeBody(msg), 'Mã: 012345');
});

test('gửi thư mã đăng nhập: đủ các bước SMTP, đúng người nhận, đúng mã', async (t) => {
  const { log, env } = await fakeSmtp(t);
  await sendLoginCode('khach@example.com', '012345', 5, { env, allowPlaintextForTests: true });
  const verbs = log.commands.map((c) => c.split(' ')[0]);
  assert.deepEqual(verbs, ['EHLO', 'AUTH', 'MAIL', 'RCPT', 'DATA', 'QUIT']);
  assert.equal(log.commands[1], `AUTH PLAIN ${Buffer.from('\0quan@gmail.com\0abcd efgh ijkl mnop').toString('base64')}`);
  assert.equal(log.commands[2], 'MAIL FROM:<quan@gmail.com>');
  assert.equal(log.commands[3], 'RCPT TO:<khach@example.com>');
  assert.match(log.data, /^From: .+ <quan@gmail\.com>\r\nTo: khach@example\.com\r\n/);
  assert.equal(decodeBody(log.data), 'Mã đăng nhập của bạn: 012345\r\nMã dùng được 5 phút. Đừng đưa mã này cho ai.\r\n');
});

test('máy chủ chỉ nhận AUTH LOGIN thì đăng nhập kiểu LOGIN', async (t) => {
  const { log, env } = await fakeSmtp(t, { ext: ['AUTH LOGIN'] });
  await sendMail({ to: 'k@example.com', subject: 's', text: 't' }, { env, allowPlaintextForTests: true });
  assert.deepEqual(log.commands.slice(1, 4), [
    'AUTH LOGIN',
    Buffer.from('quan@gmail.com').toString('base64'),
    Buffer.from('abcd efgh ijkl mnop').toString('base64'),
  ]);
  assert.equal(log.commands[4], 'MAIL FROM:<quan@gmail.com>');
});

test('không có STARTTLS thì không gửi mật khẩu qua kết nối chưa mã hóa', async (t) => {
  const { log, env } = await fakeSmtp(t);
  await assert.rejects(
    sendLoginCode('khach@example.com', '012345', 5, { env }),
    /không hỗ trợ STARTTLS: không gửi mật khẩu/,
  );
  assert.ok(!log.commands.some((c) => c.startsWith('AUTH')), 'chưa gửi lệnh AUTH');
});

test('sai mật khẩu ứng dụng: báo lỗi rõ, không lộ mật khẩu hay mã', async (t) => {
  const { env } = await fakeSmtp(t, { authOk: false });
  await assert.rejects(sendLoginCode('khach@example.com', '012345', 5, { env, allowPlaintextForTests: true }), (err) => {
    assert.match(err.message, /từ chối bước AUTH \(sai SMTP_USER \/ SMTP_PASS\?\): 535/);
    for (const secret of ['abcd efgh ijkl mnop', Buffer.from('\0quan@gmail.com\0abcd efgh ijkl mnop').toString('base64'), '012345']) {
      assert.ok(!err.message.includes(secret));
    }
    return true;
  });
});

test('máy chủ SMTP không mở: báo lỗi, không treo', async () => {
  const env = { SMTP_HOST: '127.0.0.1', SMTP_PORT: '1', SMTP_SECURE: 'false', SMTP_USER: 'a@gmail.com', SMTP_PASS: 'x', SMTP_FROM: 'a@gmail.com' };
  await assert.rejects(sendMail({ to: 'k@example.com', subject: 's', text: 't' }, { env }), /ECONNREFUSED/);
});
