#!/usr/bin/env bash
# Khôi phục một bản sao lưu vào database ở RESTORE_DATABASE_URL (ghi đè các bảng có trong bản sao lưu).
# Dùng:  DATABASE_URL='<database đang chạy>' RESTORE_DATABASE_URL='<database đích>' scripts/restore.sh backups/<file>.sql.gz
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/db-common.sh"

[[ $# -eq 1 ]] || die "cách dùng: scripts/restore.sh <file.sql.gz>"
file=$1
[[ -f $file ]] || die "không thấy file $file"
[[ -n ${RESTORE_DATABASE_URL:-} ]] || die "chưa đặt biến RESTORE_DATABASE_URL"
# Cần DATABASE_URL để biết đâu là database đang chạy mà tránh.
[[ -n ${DATABASE_URL:-} ]] || die "chưa đặt biến DATABASE_URL (dùng để chặn ghi nhầm vào database đang chạy)"

source_id=$(db_id "$DATABASE_URL")
target_id=$(db_id "$RESTORE_DATABASE_URL")
[[ $source_id != "$target_id" ]] || die "từ chối: database đích trùng với DATABASE_URL ($target_id)"
gzip -t "$file" || die "file nén bị hỏng"

name=${target_id##*/}
echo "Sẽ GHI ĐÈ dữ liệu của: $target_id"
echo "Bằng bản sao lưu:      $file"
read -r -p "Gõ đúng tên database đích ($name) để tiếp tục: " answer || answer=''
[[ $answer == "$name" ]] || die "đã hủy, chưa ghi gì"

# Một giao dịch: lỗi ở đâu thì hoàn lại toàn bộ.
gunzip -c "$file" | pg_run psql "$RESTORE_DATABASE_URL" -X -q -v ON_ERROR_STOP=1 --single-transaction >/dev/null
echo "Khôi phục xong."
# Bản sao lưu không kèm quyền: cấp lại cho vai của server (database nhiều quán mới có vai này).
if [[ $(pg_run psql "$RESTORE_DATABASE_URL" -X -At -c "SELECT to_regclass('public.shop_members') IS NOT NULL") == t ]]; then
  pg_run psql "$RESTORE_DATABASE_URL" -X -q -v ON_ERROR_STOP=1 --single-transaction < "$(dirname "$0")/../api/db/grants.sql" >/dev/null
  echo "Đã cấp lại quyền cho vai caphego_app."
fi
