#!/usr/bin/env bash
# Dựng hai bản web (PWA) để server phục vụ cùng địa chỉ với API:
#   api/public/       trang khách đặt món   → http://<máy chủ>/
#   api/public/quan/  quầy và quản trị      → http://<máy chủ>/quan/
# Dùng:  scripts/build-web.sh
set -euo pipefail
cd "$(dirname "$0")/../app"
# --no-web-resources-cdn: chép CanvasKit vào bản dựng, không tải từ máy chủ Google lúc chạy.
build() { flutter build web -t "$1" --release --no-web-resources-cdn --base-href "$2" --output="../api/public$2"; }
build lib/main_shop.dart /
build lib/main_pos.dart /quan/
