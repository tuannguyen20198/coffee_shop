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
