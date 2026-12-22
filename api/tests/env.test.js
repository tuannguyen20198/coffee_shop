// Kiểm biến môi trường lúc khởi động (src/env.js). Không cần database.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const fs = require('node:fs');
const { spawnSync } = require('node:child_process');
const { checkEnv, assertEnv } = require('../src/env');

const SECRET = 'khoa-chi-de-thu-cau-hinh-0123456789abcdef';
const ok = { DATABASE_URL: 'postgres://u:p@db:5432/caphego', AUTH_SECRET: SECRET };

test('đủ 2 biến bắt buộc, email mặc định file: không lỗi', () => {
  assert.deepEqual(checkEnv(ok), []);
});

test('thiếu DATABASE_URL và AUTH_SECRET: báo cả hai, nêu tên biến', () => {
  const problems = checkEnv({});
  assert.equal(problems.length, 2);
  assert.match(problems[0], /DATABASE_URL/);
  assert.match(problems[1], /AUTH_SECRET/);
});

test('giá trị sai dạng: báo từng biến, không in giá trị ra', () => {
  const problems = checkEnv({
    DATABASE_URL: 'mysql://bi-mat@x/y',
    AUTH_SECRET: 'ngan-qua-bi-mat',
    PORT: '99999',
    OPEN_TIME: '6h',
    OTP_MAX_ATTEMPTS: '-1',
    EMAIL_MODE: 'fax',
  });
  for (const name of ['DATABASE_URL', 'AUTH_SECRET', 'PORT', 'OPEN_TIME', 'OTP_MAX_ATTEMPTS', 'EMAIL_MODE']) {
    assert.ok(problems.some((p) => p.includes(name)), `thiếu báo lỗi cho ${name}`);
  }
  assert.ok(!problems.join('\n').includes('bi-mat'), 'không được in giá trị biến');
});

test('EMAIL_MODE=smtp thiếu SMTP_*: liệt kê đúng các biến thiếu', () => {
  const problems = checkEnv({ ...ok, EMAIL_MODE: 'smtp', SMTP_HOST: 'smtp.gmail.com', SMTP_PORT: '465' });
  assert.deepEqual(problems, ['EMAIL_MODE=smtp nhưng thiếu: SMTP_USER, SMTP_PASS, SMTP_FROM.']);
});

test('máy chủ thật (NODE_ENV=production) không cho EMAIL_MODE=file', () => {
  assert.match(checkEnv({ ...ok, NODE_ENV: 'production' })[0], /EMAIL_MODE=file/);
});

test('FIREBASE_KEY_PATH: bỏ trống thì không lỗi; trỏ tới file không có thì báo, không in đường dẫn', () => {
  assert.deepEqual(checkEnv({ ...ok, FIREBASE_KEY_PATH: '' }), []);
  const problems = checkEnv({ ...ok, FIREBASE_KEY_PATH: 'khong-co/bi-mat-firebase.json' });
  assert.equal(problems.length, 1);
  assert.match(problems[0], /FIREBASE_KEY_PATH/);
  assert.ok(!problems[0].includes('bi-mat-firebase'));
});

test('FIREBASE_KEY_PATH trỏ tới file có thật (tương đối từ api/): không lỗi; config giữ đường dẫn tuyệt đối', () => {
  // Dùng chính package.json làm "file có thật": bài này chỉ kiểm có file, không đọc khóa.
  assert.deepEqual(checkEnv({ ...ok, FIREBASE_KEY_PATH: 'package.json' }), []);
  const saved = process.env.FIREBASE_KEY_PATH;
  process.env.FIREBASE_KEY_PATH = 'package.json';
  delete require.cache[require.resolve('../src/config')];
  try {
    assert.equal(require('../src/config').firebaseKeyPath, path.join(__dirname, '..', 'package.json'));
  } finally {
    if (saved === undefined) delete process.env.FIREBASE_KEY_PATH;
    else process.env.FIREBASE_KEY_PATH = saved;
    delete require.cache[require.resolve('../src/config')];
  }
});

test('assertEnv có lỗi: in một khối rõ ràng rồi thoát mã 1', () => {
  let printed = '';
  let code = null;
  assertEnv({}, { log: (m) => (printed = m), exit: (c) => (code = c) });
  assert.equal(code, 1);
  assert.match(printed, /api\/\.env/);
  assert.match(printed, /api\/\.env\.example/);
});

test('chạy thật `node src/server.js` thiếu biến: thoát mã 1 ngay, không mở cổng, không in stack', () => {
  const r = spawnSync(process.execPath, [path.join(__dirname, '..', 'src', 'server.js')], {
    env: { PATH: process.env.PATH, PORT: '1' },
    encoding: 'utf8',
    timeout: 10_000,
  });
  assert.equal(r.status, 1);
  assert.match(r.stderr, /Thiếu DATABASE_URL/);
  assert.match(r.stderr, /Thiếu AUTH_SECRET/);
  assert.doesNotMatch(r.stderr, /at .*\.js:\d+/);
  assert.doesNotMatch(r.stdout, /đang chạy/);
});

test('api/.env.example có đủ mọi biến server đọc', () => {
  const example = fs.readFileSync(path.join(__dirname, '..', '.env.example'), 'utf8');
  const listed = new Set([...example.matchAll(/^#?\s?([A-Z][A-Z0-9_]+)=/gm)].map((m) => m[1]));
  const src = path.join(__dirname, '..', 'src');
  const used = new Set();
  for (const file of fs.readdirSync(src, { recursive: true })) {
    if (!file.endsWith('.js')) continue;
    const code = fs.readFileSync(path.join(src, file), 'utf8');
    for (const m of code.matchAll(/(?:process\.env|env)(?:\.([A-Z][A-Z0-9_]+)|\[['"]([A-Z][A-Z0-9_]+)['"]\])/g)) used.add(m[1] || m[2]);
    for (const m of code.matchAll(/(?:readTime|readInt|has)\('([A-Z][A-Z0-9_]+)'/g)) used.add(m[1]);
  }
  const missing = [...used].filter((name) => !listed.has(name));
  assert.deepEqual(missing, [], `api/.env.example thiếu: ${missing.join(', ')}`);
});
