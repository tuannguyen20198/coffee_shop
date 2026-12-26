#!/usr/bin/env bash
# Sao lưu, thử khôi phục, chép thêm một bản (nếu muốn). Dùng cho lịch hằng ngày, chạy tay cũng được.
# Cấu hình (ngoài Git, chỉ mình bạn đọc được): ~/.config/caphego/backup.env
#   DATABASE_URL='postgres://...'
#   BACKUP_COPY_DIR="$HOME/đường/dẫn/thư mục khác"    # không bắt buộc
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
config=${CAPHEGO_BACKUP_CONFIG:-$HOME/.config/caphego/backup.env}
[[ -f $config ]] || { echo "Lỗi: chưa có file cấu hình $config" >&2; exit 1; }
source "$config"
export DATABASE_URL
export BACKUP_DIR=${BACKUP_DIR:-$here/../backups}

# Ghi kết quả vào nhật ký; lỗi thì hiện thông báo trên máy Mac.
mkdir -p "$BACKUP_DIR"
log="$BACKUP_DIR/backup.log"
finish() {
  local code=$?
  if (( code != 0 )); then
    echo "$(date '+%F %T') THẤT BẠI (mã $code)" >>"$log"
    command -v osascript >/dev/null 2>&1 &&
      osascript -e 'display notification "Xem backups/backup.log" with title "Sao lưu quán THẤT BẠI"' || true
  fi
}
trap finish EXIT

{
  "$here/backup.sh"
  "$here/verify-backup.sh"
  if [[ -n ${BACKUP_COPY_DIR:-} ]]; then
    mkdir -p "$BACKUP_COPY_DIR"
    latest=$(ls -1t "$BACKUP_DIR"/caphego-*.sql.gz | head -1)
    cp "$latest" "$BACKUP_COPY_DIR/"
    echo "Đã chép thêm một bản vào $BACKUP_COPY_DIR"
  fi
  echo "$(date '+%F %T') xong"
} >>"$log" 2>&1
tail -n 3 "$log"
