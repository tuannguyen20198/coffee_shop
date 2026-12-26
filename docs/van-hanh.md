# Vận hành CàPhê Go

## Hiện trạng

- **Chưa có máy chủ thật.** Server mới chạy trên máy lập trình.
- Database trên mạng: Neon (PostgreSQL 16). Server chạy thử đã từng trỏ vào đây.
- `app/env/prod.json` còn trống.

## 1. Đưa lên Railway

> **Chưa từng làm trên dự án này.** Các bước dưới đây viết theo [tài liệu Railway](https://docs.railway.com/) đọc ngày 25/12/2026, chưa chạy thử. Giá và giao diện có thể đã đổi.

Giá lúc đọc ([nguồn](https://docs.railway.com/pricing/plans)): gói Free 0 USD kèm 5 USD dùng mỗi tháng, không cần thẻ, có thể ngủ khi rảnh; gói Hobby 5 USD/tháng.

1. Tạo project, thêm một service rỗng.
2. Settings → **Root Directory** = `api`, rồi nối repo GitHub. Railway tự dùng `api/Dockerfile`.
3. **+ New** → PostgreSQL.
4. Tab **Variables** của service API, thêm (chỉ nhập giá trị trên Railway):
   - `DATABASE_URL` = `${{Postgres.DATABASE_URL}}` (đổi `Postgres` nếu service database tên khác)
   - `AUTH_SECRET` (tạo mới bằng `openssl rand -hex 32`, không dùng lại khóa trên máy)
   - `EMAIL_MODE` = `smtp`, `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM`
   - `FIREBASE_KEY_PATH`: **chưa rõ**. Server chỉ đọc khóa từ file, mà khóa không nằm trong Git hay image. Để trống thì không có thông báo đẩy.
5. Tạo bảng trên database mới, dùng địa chỉ công khai (`DATABASE_PUBLIC_URL`). **Không nạp file seed.**
   ```sh
   read -rs "URL?Địa chỉ database: "; export URL; echo
   for f in api/db/schema.sql api/db/migrations/*.up.sql; do
     docker run --rm -i -e URL postgres:16 sh -c 'psql "$URL" -v ON_ERROR_STOP=1 -q' < "$f"
   done
   ```
6. Settings → Healthcheck kiểu HTTP, đường dẫn `/api/v1/health`.
7. Deploy. Settings → Networking → tạo tên miền công khai (https).
8. Ghi `https://<tên-miền>/api/v1` vào `app/env/prod.json`.

## 2. Quay về bản trước

**Trên Railway** (chưa thử): tab Deployments → menu của bản cũ → **Rollback**. Nút này chỉ còn trong thời gian Railway giữ image (Free: 24 giờ, Hobby: 72 giờ). Quá hạn thì dùng **Redeploy** để build lại bản cũ.

**Bằng Git:**

```sh
git log --oneline -10
git revert <mã-commit>      # tạo commit mới đảo lại commit lỗi
git push
```

Quay code **không** quay database. Muốn bỏ một migration thì chạy file `.down.sql` tương ứng, nhưng nó **xóa dữ liệu** của cột hoặc bảng đó. Sao lưu trước.

## 3. Xem log

| Ở đâu | Cách xem |
|---|---|
| `npm run dev` | ngay trong cửa sổ Terminal đang chạy |
| Docker Compose | `docker compose logs -f api` |
| Railway (chưa thử) | bấm vào bản deploy → Build Logs / Deploy Logs, hoặc `railway logs` |
| GitHub Actions | tab Actions của repo |

Log không ghi mã đăng nhập hay mã điện thoại. Dòng cần để ý: `Gửi mã đăng nhập lỗi`, `Gửi thông báo đẩy đơn … lỗi`.

## 4. Kiểm server còn sống

```sh
curl -i https://<tên-miền>/api/v1/health     # trên máy: http://localhost:3000/api/v1/health
```

Đúng: HTTP 200, `{"data":{"status":"ok"}}`. **`/health` không kiểm database.** Muốn biết database có kết nối được thì gọi thêm `/api/v1/menu`.

## 5. Sao lưu và khôi phục

Cần Docker (hoặc `pg_dump`, `psql` cài sẵn). Nhập địa chỉ kiểu ẩn để mật khẩu không vào lịch sử Terminal (lệnh cho zsh).

```sh
# Sao lưu → backups/caphego-<ngày>-<giờ>.sql.gz (xóa bản quá 7 ngày)
read -rs "DATABASE_URL?Địa chỉ database đang dùng: "; export DATABASE_URL; echo
scripts/backup.sh

# Khôi phục vào database KHÁC (nên là database trống)
read -rs "RESTORE_DATABASE_URL?Địa chỉ database đích: "; export RESTORE_DATABASE_URL; echo
scripts/restore.sh backups/<tên-file>.sql.gz
```

Sau khi khôi phục: đổi `DATABASE_URL` của server sang database đích, khởi động lại, gọi `/api/v1/menu`.

`backups/` chứa dữ liệu khách và chỉ nằm trên máy chạy lệnh. Nên chép thêm một bản ra nơi khác.

### Sao lưu tự động hằng ngày (macOS)

`scripts/backup-daily.sh` sao lưu, **thử khôi phục** vào database tạm, rồi chép thêm một bản nếu có đặt `BACKUP_COPY_DIR`. Kết quả ghi ở `backups/backup.log`; hỏng thì máy hiện thông báo.

```sh
# 1. File cấu hình (ngoài Git, chỉ mình bạn đọc được)
mkdir -p ~/.config/caphego && touch ~/.config/caphego/backup.env && chmod 600 ~/.config/caphego/backup.env
open -e ~/.config/caphego/backup.env      # thêm dòng: DATABASE_URL='postgres://…'
# 2. Chạy thử một lần bằng tay
scripts/backup-daily.sh
# 3. Đặt lịch 14:30 mỗi ngày (bỏ lịch: thêm chữ remove)
scripts/install-backup-schedule.sh
```

- Máy phải bật và Docker phải đang chạy. Máy ngủ lúc đến giờ thì chạy khi thức dậy; tắt máy thì bỏ qua hôm đó.
- Bản sao lưu cũ quá 7 ngày bị xóa trong `backups/`. Bản chép thêm **không** tự xóa.
- `BACKUP_COPY_DIR` trỏ vào thư mục đồng bộ đám mây thì dữ liệu khách (email, số điện thoại) nằm trên đám mây đó.
- Chỉ thử khôi phục: `scripts/verify-backup.sh`.

### RPO và RTO

**RPO** (mất tối đa bao nhiêu dữ liệu): **chưa có mức bảo đảm.** Sao lưu đang chạy tay, không có lịch, nên mất mọi thay đổi từ lần chạy `backup.sh` gần nhất. Mức mong muốn: **chưa rõ**.

**RTO** (bao lâu chạy lại được): mới đo **riêng phần chạy script**, ngày 25/12/2026, trên database thử ở máy lập trình (20 món, 5 đơn, file 6,5 KB), 3 lần:

| Bước | Thời gian đo được |
|---|---|
| Sao lưu | 0,5 – 0,9 giây |
| Khôi phục | 0,4 – 0,5 giây |

**RTO đầy đủ: chưa đo** (phát hiện sự cố, tạo database mới, nhập địa chỉ, đổi cấu hình server, kiểm lại). Số trên không đại diện cho dữ liệu thật hay database ở xa.
