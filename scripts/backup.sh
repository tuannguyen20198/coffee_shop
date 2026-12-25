#!/usr/bin/env bash
# Sao lưu database ở DATABASE_URL ra backups/caphego-<ngày giờ>.sql.gz, xóa bản cũ quá 7 ngày.
# Dùng:  DATABASE_URL='postgres://...' scripts/backup.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/db-common.sh"

[[ -n ${DATABASE_URL:-} ]] || die "chưa đặt biến DATABASE_URL"
dir=${BACKUP_DIR:-$here/../backups}
target=$(db_id "$DATABASE_URL")

umask 077                       # bản sao lưu có email khách: chỉ mình bạn đọc được
mkdir -p "$dir"
file="$dir/caphego-$(date +%Y%m%d-%H%M%S).sql.gz"
tmp="$file.tmp"
trap 'rm -f "$tmp"' EXIT        # lỗi giữa chừng thì không để lại file dở

echo "Đang sao lưu $target ..."
pg_run pg_dump "$DATABASE_URL" --clean --if-exists --no-owner --no-privileges | gzip > "$tmp"
gzip -t "$tmp"
mv "$tmp" "$file"
echo "Xong: $file ($(du -h "$file" | cut -f1 | tr -d ' '))"

# Chỉ xóa file do script này tạo, và chỉ sau khi bản mới đã xong.
find "$dir" -maxdepth 1 -type f -name 'caphego-*.sql.gz' -mmin +$((7 * 24 * 60)) -print -delete |
  sed 's/^/Đã xóa bản quá 7 ngày: /'
