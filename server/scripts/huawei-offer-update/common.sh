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
replaced=(index.js iap.js huaweiMembership.js membershipService.js)
exec 9>/root/qingye-huawei-offer-update.lock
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
# Puts back the replaced files.
restore_files() {
  local name
  for name in "${replaced[@]}"; do cat "$backup/$name" > "$live/$name" || return 1; done
}
