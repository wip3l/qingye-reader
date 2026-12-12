#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
unset HTTP_PROXY HTTPS_PROXY ALL_PROXY http_proxy https_proxy all_proxy
test "$(id -u)" -eq 0
live=/www/wwwroot/qingye.icynol.com
node=/www/server/nodejs/v22.23.1/bin/node
service=legado-account.service
# cloudFileService.js gets exact compiled hunks; nothing else changes.
patched=(cloudFileService.js)
migrations=(040_cloud_ornament_files.sql)
psql=(runuser -u postgres -- /www/server/pgsql/bin/psql -X -w -h /tmp -d legado_commerce -v ON_ERROR_STOP=1 -At)
exec 9>/root/qingye-cloud-ornament-update.lock
flock -n 9
test -x "$node"
test "$(systemctl show "$service" -p WorkingDirectory --value)" = "$live"

json_ok() {
  "$node" -e 'let s="";process.stdin.on("data",x=>s+=x);process.stdin.on("end",()=>{try{process.exit(JSON.parse(s).ok===true?0:1)}catch{process.exit(1)}})'
}
health() {
  local attempt
  for attempt in {1..20}; do
    if curl -q --proxy '' --noproxy '*' --fail --silent --max-time 3 http://127.0.0.1:8080/health | json_ok; then return 0; fi
    sleep 1
  done
  return 1
}
restore_files() {
  local name
  for name in "${patched[@]}"; do cat "$backup/$name" > "$live/$name" || return 1; done
}
# Both kind checks list ORNAMENT (after migration 040).
ornament_kinds_ready() {
  test "$("${psql[@]}" -c "SELECT count(*) FROM pg_constraint WHERE conname IN
    ('cloud_files_kind_check','cloud_file_tombstones_kind_check') AND pg_get_constraintdef(oid) LIKE '%ORNAMENT%'")" = 2
}
