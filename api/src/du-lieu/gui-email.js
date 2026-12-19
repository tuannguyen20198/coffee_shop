// Gửi thư mã đăng nhập qua SMTP (Gmail hoặc hãng khác), chỉ dùng node:net / node:tls có sẵn, không thêm thư viện.
// Đọc cấu hình từ biến môi trường lúc gửi: SMTP_HOST, SMTP_PORT, SMTP_SECURE, SMTP_USER, SMTP_PASS, SMTP_FROM.
// Không bao giờ ghi mã hay mật khẩu SMTP ra log hay vào câu báo lỗi.
const net = require('node:net');
const tls = require('node:tls');
const { randomUUID } = require('node:crypto');
const { StringDecoder } = require('node:string_decoder');

const TIMEOUT_MS = 15_000;
const CLIENT_NAME = 'caphego-api.local'; // tên máy tự giới thiệu ở lệnh EHLO

// Đọc và kiểm cấu hình. Báo thiếu biến nào (chỉ tên biến, không in giá trị).
function readSmtpConfig(env = process.env) {
  const missing = ['SMTP_HOST', 'SMTP_PORT', 'SMTP_USER', 'SMTP_PASS', 'SMTP_FROM'].filter((k) => !env[k]);
  if (missing.length > 0) throw new Error(`Thiếu biến môi trường SMTP: ${missing.join(', ')}`);

  const port = Number(env.SMTP_PORT);
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('SMTP_PORT phải là số cổng 1–65535');

  // SMTP_SECURE=true: mã hóa ngay từ đầu (cổng 465). false: kết nối thường rồi bắt buộc nâng lên TLS (STARTTLS, cổng 587).
  const rawSecure = (env.SMTP_SECURE || '').trim().toLowerCase();
  if (!['', 'true', 'false'].includes(rawSecure)) throw new Error('SMTP_SECURE phải là true hoặc false');
  const secure = rawSecure === '' ? port === 465 : rawSecure === 'true';

  return { host: env.SMTP_HOST.trim(), port, secure, user: env.SMTP_USER, pass: env.SMTP_PASS, from: parseFrom(env.SMTP_FROM) };
}

// "CàPhê Go <ban@gmail.com>" hoặc "ban@gmail.com".
function parseFrom(value) {
  const m = /^\s*(?:"?([^"<]*?)"?\s*)?<([^<>\s@]+@[^<>\s@]+)>\s*$/.exec(value) || /^\s*()([^<>\s@]+@[^<>\s@]+)\s*$/.exec(value);
  if (!m) throw new Error('SMTP_FROM phải có dạng "Tên <email>" hoặc "email"');
  return { name: (m[1] || '').trim(), address: m[2] };
}

// Chữ có dấu trong tiêu đề thư phải mã hóa (RFC 2047).
function encodeHeaderWord(text) {
  return /^[A-Za-z0-9 .,_-]*$/.test(text) ? text : `=?UTF-8?B?${Buffer.from(text, 'utf8').toString('base64')}?=`;
}

// Thư dạng chữ thường UTF-8, thân thư base64 (an toàn với dấu tiếng Việt, không dòng nào bắt đầu bằng dấu chấm).
function buildMessage({ from, to, subject, text, date = new Date() }) {
  const fromHeader = from.name ? `${encodeHeaderWord(from.name)} <${from.address}>` : from.address;
  const domain = from.address.split('@')[1];
  const body = Buffer.from(text.replace(/\r?\n/g, '\r\n'), 'utf8').toString('base64').replace(/.{76}/g, '$&\r\n');
  return [
    `From: ${fromHeader}`,
    `To: ${to}`,
    `Subject: ${encodeHeaderWord(subject)}`,
    `Date: ${date.toUTCString()}`,
    `Message-ID: <${randomUUID()}@${domain}>`,
    'MIME-Version: 1.0',
    'Content-Type: text/plain; charset=UTF-8',
    'Content-Transfer-Encoding: base64',
    '',
    body,
  ].join('\r\n');
}

// Đọc từng câu trả lời của máy chủ SMTP (có thể nhiều dòng: "250-…" rồi "250 …").
class SmtpConnection {
  constructor(socket) {
    this.pending = [];
    this.replies = [];
    this.lines = [];
    this.buffer = '';
    this.error = null;
    this.attach(socket);
  }

  attach(socket) {
    this.socket = socket;
    this.decoder = new StringDecoder('utf8');
    this.handlers = {
      data: (chunk) => this.onData(chunk),
      error: (err) => this.fail(err),
      close: () => this.fail(new Error('Máy chủ SMTP đã đóng kết nối')),
      timeout: () => socket.destroy(new Error('Máy chủ SMTP không trả lời')),
    };
    for (const [event, fn] of Object.entries(this.handlers)) socket.on(event, fn);
    socket.setTimeout(TIMEOUT_MS);
  }

  // Trước khi nâng lên TLS: thôi nghe kết nối thường, để TLS tự đọc phần còn lại.
  detach() {
    for (const [event, fn] of Object.entries(this.handlers)) this.socket.off(event, fn);
    this.socket.setTimeout(0);
    return this.socket;
  }

  onData(chunk) {
    this.buffer += this.decoder.write(chunk);
    let at;
    while ((at = this.buffer.indexOf('\r\n')) >= 0) {
      const line = this.buffer.slice(0, at);
      this.buffer = this.buffer.slice(at + 2);
      this.lines.push(line);
      if (/^\d{3}(?: |$)/.test(line)) {
        const reply = { code: Number(line.slice(0, 3)), lines: this.lines.map((l) => l.slice(4)) };
        this.lines = [];
        const waiter = this.pending.shift();
        if (waiter) waiter.resolve(reply);
        else this.replies.push(reply);
      }
    }
  }

  fail(err) {
    this.error ||= err;
    for (const waiter of this.pending.splice(0)) waiter.reject(err);
  }

  read() {
    if (this.replies.length > 0) return Promise.resolve(this.replies.shift());
    if (this.error) return Promise.reject(this.error);
    return new Promise((resolve, reject) => this.pending.push({ resolve, reject }));
  }

  // Gửi một lệnh, chờ trả lời đúng mã mong đợi. `label` là tên lệnh để báo lỗi, không lặp lại nội dung lệnh
  // (lệnh AUTH chứa mật khẩu).
  async command(line, expected, label = line.split(' ')[0]) {
    this.socket.write(`${line}\r\n`);
    return this.expect(expected, label);
  }

  async expect(expected, label) {
    const reply = await this.read();
    if (!expected.includes(reply.code)) {
      throw new Error(`Máy chủ SMTP từ chối bước ${label}: ${reply.code} ${reply.lines.join(' ').slice(0, 200)}`);
    }
    return reply;
  }
}

function waitFor(socket, event) {
  return new Promise((resolve, reject) => {
    socket.once(event, resolve);
    socket.once('error', reject);
  });
}

function extensionsOf(ehloReply) {
  return ehloReply.lines.slice(1).map((l) => l.toUpperCase());
}

// Gửi một thư. `allowPlaintextForTests` chỉ dùng trong test với máy chủ SMTP giả trên máy.
async function sendMail({ to, subject, text }, { env = process.env, allowPlaintextForTests = false } = {}) {
  const cfg = readSmtpConfig(env);
  const raw = cfg.secure
    ? tls.connect({ host: cfg.host, port: cfg.port, servername: cfg.host })
    : net.connect({ host: cfg.host, port: cfg.port });
  const conn = new SmtpConnection(raw);
  try {
    await waitFor(raw, cfg.secure ? 'secureConnect' : 'connect');
    await conn.expect([220], 'chào');
    let ehlo = await conn.command(`EHLO ${CLIENT_NAME}`, [250]);

    if (!cfg.secure) {
      if (extensionsOf(ehlo).includes('STARTTLS')) {
        await conn.command('STARTTLS', [220]);
        const secured = tls.connect({ socket: conn.detach(), servername: cfg.host });
        conn.attach(secured);
        await waitFor(secured, 'secureConnect');
        ehlo = await conn.command(`EHLO ${CLIENT_NAME}`, [250]);
      } else if (!allowPlaintextForTests) {
        throw new Error('Máy chủ SMTP không hỗ trợ STARTTLS: không gửi mật khẩu qua kết nối chưa mã hóa');
      }
    }

    const auth = extensionsOf(ehlo).find((l) => l.startsWith('AUTH')) || '';
    if (/\bPLAIN\b/.test(auth)) {
      const token = Buffer.from(`\0${cfg.user}\0${cfg.pass}`, 'utf8').toString('base64');
      await conn.command(`AUTH PLAIN ${token}`, [235], 'AUTH (sai SMTP_USER / SMTP_PASS?)');
    } else if (/\bLOGIN\b/.test(auth)) {
      await conn.command('AUTH LOGIN', [334]);
      await conn.command(Buffer.from(cfg.user, 'utf8').toString('base64'), [334], 'AUTH (SMTP_USER)');
      await conn.command(Buffer.from(cfg.pass, 'utf8').toString('base64'), [235], 'AUTH (sai SMTP_USER / SMTP_PASS?)');
    } else {
      throw new Error('Máy chủ SMTP không nhận cách đăng nhập PLAIN hay LOGIN');
    }

    await conn.command(`MAIL FROM:<${cfg.from.address}>`, [250], 'MAIL FROM (SMTP_FROM)');
    await conn.command(`RCPT TO:<${to}>`, [250, 251], 'RCPT TO (người nhận)');
    await conn.command('DATA', [354]);
    const message = buildMessage({ from: cfg.from, to, subject, text });
    // Dòng bắt đầu bằng "." phải nhân đôi dấu chấm (RFC 5321), rồi kết thúc bằng một dòng chỉ có ".".
    conn.socket.write(`${message.replace(/^\./gm, '..')}\r\n.\r\n`);
    await conn.expect([250], 'gửi nội dung thư');
    await conn.command('QUIT', [221]).catch(() => {});
  } finally {
    conn.socket.destroy();
  }
}

// Thư mã đăng nhập CàPhê Go.
function loginCodeMail(to, code, ttlMinutes) {
  return {
    to,
    subject: 'Mã đăng nhập CàPhê Go',
    text: [`Mã đăng nhập của bạn: ${code}`, `Mã dùng được ${ttlMinutes} phút. Đừng đưa mã này cho ai.`, ''].join('\n'),
  };
}

async function sendLoginCode(to, code, ttlMinutes, options) {
  await sendMail(loginCodeMail(to, code, ttlMinutes), options);
}

module.exports = { sendLoginCode, sendMail, readSmtpConfig, buildMessage, loginCodeMail };
