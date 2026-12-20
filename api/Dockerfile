# Image chạy máy chủ API CàPhê Go (Node 22 theo ADR 0002, package.json: engines >=22.9).
# Dựng (trong thư mục api/):  docker build -t caphego-api .
# Chạy:  docker run --rm -p 3000:3000 -e DATABASE_URL=... -e AUTH_SECRET=... -e EMAIL_MODE=smtp -e SMTP_HOST=... caphego-api
# Biến môi trường truyền lúc chạy (docker run -e / --env-file, hoặc docker compose); image không chứa .env.

FROM node:22-alpine

# production: npm bỏ thư viện chỉ dùng khi phát triển; server tắt hộp thư giả (EMAIL_MODE=file) — phải gửi mail bằng SMTP.
ENV NODE_ENV=production
WORKDIR /app

# 1) Chỉ chép danh sách thư viện rồi cài trước. Mã đổi mà package*.json không đổi thì Docker dùng lại lớp đã cài,
#    không phải tải lại thư viện mỗi lần dựng.
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

# 2) Chép mã sau. openapi.yaml cần cho trang /docs.
#    File thuộc root, user node chỉ đọc được: server không cần ghi gì vào /app khi chạy.
COPY src ./src
COPY openapi.yaml ./

# 3) Từ đây chạy bằng user node (có sẵn trong image node, uid 1000), không chạy bằng root.
USER node

EXPOSE 3000

# Gọi GET /api/v1/health (mọi địa chỉ đều bắt đầu bằng /api/v1). Dùng fetch có sẵn của Node, không cần cài curl.
# Việc này không cần database, nên chỉ báo "server còn sống", không báo database có kết nối được không.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD ["node", "-e", "fetch('http://127.0.0.1:' + (process.env.PORT || 3000) + '/api/v1/health').then(r => process.exit(r.ok ? 0 : 1), () => process.exit(1))"]

# Chạy thẳng node (không qua npm start): npm start đọc file .env, trong image không có, và npm đứng giữa
# làm tín hiệu dừng khó tới node.
# Server tự bắt SIGTERM (src/shutdown.js): `docker stop` dừng gọn trong ~0,2 giây, không cần `--init`.
CMD ["node", "src/server.js"]
