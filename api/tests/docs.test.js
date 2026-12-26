// Trang tài liệu Swagger (/docs) và api/openapi.yaml khớp với các route có thật trong code.
const { test, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { startServer, closeDb } = require('./helpers');

after(closeDb);

const yamlText = fs.readFileSync(path.join(__dirname, '..', 'openapi.yaml'), 'utf8');

// Lấy "METHOD /đường-dẫn" trong mục paths của openapi.yaml (đường dẫn thụt 2, method thụt 4).
function documentedRoutes() {
  const pathsBlock = yamlText.split(/^paths:\s*$/m)[1].split(/^components:\s*$/m)[0];
  const routes = [];
  let current;
  for (const line of pathsBlock.split('\n')) {
    const p = /^ {2}(\/\S*):\s*$/.exec(line);
    if (p) { current = p[1]; continue; }
    const m = /^ {4}(get|post|put|patch|delete):\s*$/.exec(line);
    if (m) routes.push(`${m[1].toUpperCase()} ${current}`);
  }
  return routes.sort();
}

// Lấy route khai báo trong code: router.get('/x', …) ở src/routes, api.get('/x', …) ở server.js.
function codeRoutes() {
  const files = [path.join(__dirname, '..', 'src', 'server.js'),
    // pageRoutes là trang web, không phải API.
    ...fs.readdirSync(path.join(__dirname, '..', 'src', 'routes')).filter((f) => f !== 'pageRoutes.js').map((f) => path.join(__dirname, '..', 'src', 'routes', f))];
  const routes = [];
  for (const file of files) {
    for (const m of fs.readFileSync(file, 'utf8').matchAll(/\b(?:router|api)\.(get|post|put|patch|delete)\(\s*'([^']+)'/g)) {
      routes.push(`${m[1].toUpperCase()} ${m[2].replace(/:(\w+)/g, (_, n) => `{${n === 'orderCode' ? 'order_code' : n}}`)}`);
    }
  }
  return routes.sort();
}

test('openapi.yaml mô tả đúng và đủ các route có trong code', () => {
  assert.deepEqual(documentedRoutes(), codeRoutes());
  assert.match(yamlText, /^openapi: 3\./m);
  assert.match(yamlText, /^ {2}- url: \/api\/v1$/m, 'địa chỉ giữ /api/v1 ở đầu');
});

test('mọi việc trong openapi.yaml gọi được (không rơi vào 404 "địa chỉ không có")', async (t) => {
  const call = await startServer(t);
  const errLog = console.error;
  console.error = () => {};
  t.after(() => { console.error = errLog; });
  for (const route of documentedRoutes()) {
    const [method, p] = route.split(' ');
    const res = await call(method, p.replace('{order_code}', 'CPG-0001'), { body: method === 'GET' ? undefined : {} });
    assert.notEqual(res.body.error?.code, 'NOT_FOUND', `${route} không có trong server`);
  }
});

test('GET /docs trả trang Swagger, GET /docs/openapi.yaml trả file YAML', async (t) => {
  const server = require('../src/server').listen(0);
  t.after(() => server.close());
  await new Promise((r) => server.once('listening', r));
  const base = `http://127.0.0.1:${server.address().port}`;

  const page = await fetch(`${base}/docs/`);
  assert.equal(page.status, 200);
  assert.match(page.headers.get('content-type'), /text\/html/);
  assert.match(await page.text(), /swagger-ui/i);

  const init = await fetch(`${base}/docs/swagger-ui-init.js`);
  assert.match(await init.text(), /\/docs\/openapi\.yaml/);

  const file = await fetch(`${base}/docs/openapi.yaml`);
  assert.equal(file.status, 200);
  assert.match(file.headers.get('content-type'), /yaml/);
  assert.equal(await file.text(), yamlText);
});
