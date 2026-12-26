#!/usr/bin/env bash
# Đặt lịch sao lưu hằng ngày trên macOS (launchd). Mặc định 14:30, sau giờ bán.
# Dùng:  scripts/install-backup-schedule.sh [giờ] [phút]   |   scripts/install-backup-schedule.sh remove
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
label=vn.tamtambong.backup
plist="$HOME/Library/LaunchAgents/$label.plist"

if [[ ${1:-} == remove ]]; then
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
  rm -f "$plist"
  echo "Đã bỏ lịch sao lưu."
  exit 0
fi

hour=${1:-14}
minute=${2:-30}
[[ $hour =~ ^([0-9]|1[0-9]|2[0-3])$ && $minute =~ ^([0-9]|[1-5][0-9])$ ]] || { echo "Lỗi: giờ 0–23, phút 0–59" >&2; exit 1; }
[[ -f $HOME/.config/caphego/backup.env ]] || { echo "Lỗi: tạo ~/.config/caphego/backup.env trước (xem docs/van-hanh.md)" >&2; exit 1; }

mkdir -p "$HOME/Library/LaunchAgents"
# launchd không đọc PATH của Terminal nên phải nêu chỗ có docker.
cat >"$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$here/backup-daily.sh</string></array>
  <key>StartCalendarInterval</key><dict><key>Hour</key><integer>$((10#$hour))</integer><key>Minute</key><integer>$((10#$minute))</integer></dict>
  <key>EnvironmentVariables</key><dict><key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin</string></dict>
</dict></plist>
PLIST
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$plist"
printf 'Đã đặt lịch sao lưu hằng ngày lúc %02d:%02d.\n' "$((10#$hour))" "$((10#$minute))"
