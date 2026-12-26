#!/usr/bin/env bash
# Thử khôi phục một bản sao lưu vào database tạm trong Docker rồi bỏ đi. Không đụng database đang chạy.
# Dùng:  scripts/verify-backup.sh [backups/<file>.sql.gz]   (không nêu file thì lấy bản mới nhất)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/db-common.sh"

dir=${BACKUP_DIR:-$here/../backups}
file=${1:-$(ls -1t "$dir"/caphego-*.sql.gz 2>/dev/null | head -1 || true)}
[[ -n $file && -f $file ]] || die "không thấy bản sao lưu nào"
gzip -t "$file" || die "file nén bị hỏng"
command -v docker >/dev/null 2>&1 || die "cần Docker để thử khôi phục"

name="caphego-verify-$$"
trap 'docker rm -f "$name" >/dev/null 2>&1 || true' EXIT
docker run -d --name "$name" -e POSTGRES_PASSWORD="$name" "$PG_IMAGE" >/dev/null
for _ in $(seq 1 60); do
  docker exec "$name" pg_isready -h 127.0.0.1 -U postgres -q && break
  sleep 1
done

gunzip -c "$file" | docker exec -i "$name" psql -U postgres -X -q -v ON_ERROR_STOP=1 --single-transaction >/dev/null
# Đếm vài bảng chính: khôi phục được nhưng rỗng cũng là hỏng.
counts=$(docker exec "$name" psql -U postgres -X -At -F ' ' -c \
  "SELECT (SELECT count(*) FROM users), (SELECT count(*) FROM products), (SELECT count(*) FROM pos_orders)")
read -r users products orders <<<"$counts"
(( users > 0 && products > 0 )) || die "khôi phục xong nhưng không có tài khoản hoặc món nào"
echo "Bản sao lưu dùng được: $(basename "$file") — $users tài khoản, $products món, $orders đơn."
