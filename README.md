# CàPhê Go

Ứng dụng đặt trước cà phê: app Flutter + máy chủ API.

## Cấu trúc thư mục

- `app/` — ứng dụng Flutter (giao diện điện thoại: menu, chọn số lượng, đặt trước).
- `api/` — máy chủ API cho app.
- `api/src/` — mã nguồn máy chủ (định tuyến, xử lý yêu cầu).
- `api/db/migrations/` — các bước tạo/sửa bảng cơ sở dữ liệu, chạy theo thứ tự.
- `api/db/seeds/` — dữ liệu mẫu nạp sẵn vào cơ sở dữ liệu (vd: danh sách món).
- `api/tests/` — kiểm thử tự động cho máy chủ.
- `docs/` — tài liệu chung của dự án.
- `docs/dac-ta/` — đặc tả tính năng: app cần làm gì, quy tắc nghiệp vụ.
- `docs/adr/` — ghi lại các quyết định kỹ thuật quan trọng và lý do (Architecture Decision Record).
- `docs/ban-giao/` — tài liệu bàn giao: cách cài đặt, chạy, triển khai.
- `.claude/` — cấu hình Claude Code dùng chung cho cả nhóm.
- `.claude/commands/` — lệnh tắt tự viết (gõ `/tên-lệnh` trong Claude Code).
- `.claude/skills/` — kỹ năng: bộ hướng dẫn Claude tự dùng khi gặp việc phù hợp.
- `.claude/agents/` — trợ lý con chuyên một việc (vd: soát code, viết test).

## Cơ sở dữ liệu trên máy lập trình

Chạy ở gốc repo. Cần file `.env` chép từ `.env.example` (`cp .env.example .env`, rồi đổi mật khẩu).

```sh
# 1. Bật PostgreSQL + Adminer (http://localhost:8080), đợi báo healthy
docker compose up -d --wait

# 2. Tạo 12 bảng — chỉ chạy MỘT lần trên database trống
docker compose exec -T db sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -q' < api/db/schema.sql

# 3. Nạp lại dữ liệu mẫu — XÓA SẠCH dữ liệu cũ rồi nạp từ đầu; chạy lại bao nhiêu lần cũng được
docker compose exec -T db sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -q' < api/db/seeds/001_du_lieu_mau.sql
```

Dữ liệu mẫu: 4 nhóm, 20 món (1 món tên rất dài, 1 món hết hàng), 1 chủ quán, 1 nhân viên,
2 khách (`lan@example.com` có 5 đơn đủ 5 trạng thái, `bao@example.com` chưa có đơn), 3 voucher
(`GIAM20K` dùng được, `HETHAN10` hết hạn, `HETLUOT` hết lượt).

Không chạy `docker compose down -v`: chữ `-v` xóa luôn ổ chứa dữ liệu.
