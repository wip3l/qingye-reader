#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
unset HTTP_PROXY HTTPS_PROXY ALL_PROXY http_proxy https_proxy all_proxy
test "$(id -u)" -eq 0
live=/www/wwwroot/qingye.icynol.com
node=/www/server/nodejs/v22.23.1/bin/node
service=legado-account.service
env_file=/etc/legado-account.env
# Replaced whole after checking that the live file matches the expected build beyond whitespace.
replaced=(index.js)
migrations=(039_user_numbers.sql)
psql=(runuser -u postgres -- /www/server/pgsql/bin/psql -X -w -h /tmp -d legado_commerce -v ON_ERROR_STOP=1 -At)
exec 9>/root/qingye-user-number-update.lock
flock -n 9
test -x "$node"
test "$(systemctl show "$service" -p WorkingDirectory --value)" = "$live"

code_sum() { tr -d ' \t\r\n' < "$1" | sha256sum | cut -d' ' -f1; }
# Expected code sum of a file: before = the installed build this package replaces, after = this package's build.
expected_sum() { awk -v kind="$1" -v name="$2" '$1 == kind && $3 == name { print $2 }' "$stage/CODE_SUMS"; }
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
  for name in "${replaced[@]}"; do cat "$backup/$name" > "$live/$name" || return 1; done
}
# After migration 039 on the production database: every account numbered, numbers 0..n-1 without gaps or
# duplicates, the counter at n, and the trigger in place with its function running as the migration owner.
numbers_ready() {
  "${psql[@]}" -c "SELECT (
      (SELECT count(*) FROM app_users WHERE user_no IS NULL) = 0
      AND (SELECT COALESCE(min(user_no), 0) = 0 AND COALESCE(max(user_no), -1) + 1 = count(*)
           AND count(DISTINCT user_no) = count(*) FROM app_users)
      AND (SELECT next_no FROM app_user_no_counter) = (SELECT count(*) FROM app_users)
      AND EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'app_users_assign_user_no' AND NOT tgisinternal)
      AND EXISTS (SELECT 1 FROM pg_proc WHERE proname = 'assign_app_user_no' AND prosecdef))::text"
}
