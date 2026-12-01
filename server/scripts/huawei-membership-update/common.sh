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
replaced=(index.js accountAuth.js iap.js)
# New module.
added=(huaweiMembership.js)
migrations=(038_huawei_membership.sql)
psql=(runuser -u postgres -- /www/server/pgsql/bin/psql -X -w -h /tmp -d legado_commerce -v ON_ERROR_STOP=1 -At)
exec 9>/root/qingye-huawei-membership-update.lock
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
# Puts back the replaced files and removes the new module if it did not exist before.
restore_files() {
  local name
  for name in "${replaced[@]}"; do cat "$backup/$name" > "$live/$name" || return 1; done
  for name in "${added[@]}"; do
    if [ -f "$backup/$name" ]; then cat "$backup/$name" > "$live/$name" || return 1
    else rm -f -- "$live/$name" || return 1; fi
  done
}
# The service role (owner of point_wallets) must be able to use both new tables.
tables_ready() {
  "${psql[@]}" -c "SELECT CASE WHEN r IS NULL THEN 'no-role' ELSE
      (has_table_privilege(r, 'public.iap_membership_orders', 'SELECT,INSERT,UPDATE')
       AND has_table_privilege(r, 'public.iap_membership_subscriptions', 'SELECT,INSERT,UPDATE,DELETE'))::text END
    FROM (SELECT tableowner AS r FROM pg_tables WHERE schemaname='public' AND tablename='point_wallets') owner"
}
