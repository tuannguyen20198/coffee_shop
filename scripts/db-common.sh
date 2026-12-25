# Phần dùng chung của backup.sh và restore.sh (được nạp bằng "source", không chạy riêng).
PG_IMAGE=${PG_IMAGE:-postgres:16}

die() { echo "Lỗi: $*" >&2; exit 1; }

# pg_run <pg_dump|psql> <địa chỉ> [tham số...]
# Có lệnh trên máy thì dùng; không có thì chạy trong Docker image postgres:16.
pg_run() {
  local tool=$1 url=$2; shift 2
  if command -v "$tool" >/dev/null 2>&1; then
    "$tool" "$@" -d "$url"
    return
  fi
  command -v docker >/dev/null 2>&1 || die "máy không có $tool và cũng không có Docker"
  local net=()
  if [[ $(uname) == Linux ]]; then
    net=(--network host)
  else
    # Trong container, "localhost" là chính container → đổi sang địa chỉ của máy.
    url=$(printf '%s' "$url" | sed -E 's#(@|//)(localhost|127\.0\.0\.1)([:/])#\1host.docker.internal\3#')
  fi
  # Địa chỉ đi qua biến môi trường để mật khẩu không nằm trong lệnh docker trên máy.
  PG_URL=$url docker run --rm -i ${net[@]+"${net[@]}"} -e PG_URL "$PG_IMAGE" \
    sh -c 'tool=$1; shift; exec "$tool" "$@" -d "$PG_URL"' sh "$tool" "$@"
}

# Rút địa chỉ thành "máy:cổng/database" (bỏ tên, mật khẩu, tùy chọn) để so sánh và in ra màn hình.
db_id() {
  local url=$1 rest query='' hostport db host port=5432
  [[ $url =~ ^postgres(ql)?:// ]] || die "địa chỉ phải bắt đầu bằng postgres:// hoặc postgresql://"
  rest=${url#*://}
  [[ $rest == *\?* ]] && query=${rest#*\?} && rest=${rest%%\?*}
  # Tùy chọn sau dấu ? có thể âm thầm đổi máy đích → không nhận.
  [[ "&$query" =~ \&(host|hostaddr|port|dbname|service)= ]] && die "địa chỉ không được có host/port/dbname sau dấu ?"
  [[ $rest == */* ]] || die "địa chỉ thiếu tên database"
  hostport=${rest%/*}; hostport=${hostport##*@}; db=${rest##*/}
  host=$hostport
  [[ $hostport =~ ^(.*):([0-9]+)$ ]] && host=${BASH_REMATCH[1]} port=${BASH_REMATCH[2]}
  host=$(printf '%s' "$host" | tr '[:upper:]' '[:lower:]')
  host=${host%.}
  case $host in localhost|127.0.0.1|'[::1]'|0.0.0.0|host.docker.internal) host=localhost ;; esac
  host=${host/-pooler./.}   # Neon: địa chỉ "-pooler" trỏ cùng một database
  [[ -n $host && -n $db && $host != *,* ]] || die "địa chỉ thiếu máy hoặc database (không nhận danh sách nhiều máy)"
  printf '%s:%s/%s' "$host" "$port" "$db"
}
