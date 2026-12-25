#!/usr/bin/env bash
# Dựng bản web (PWA) của quầy cơm tấm vào api/public/ để server phục vụ cùng địa chỉ với API.
# Dùng:  scripts/build-web.sh
set -euo pipefail
cd "$(dirname "$0")/../app"
# --no-web-resources-cdn: chép CanvasKit vào bản dựng, không tải từ máy chủ Google lúc chạy.
flutter build web -t lib/main_pos.dart --release --no-web-resources-cdn --output=../api/public
