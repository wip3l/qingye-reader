#!/usr/bin/env bash
set -Eeuo pipefail
stage=$(cd -- "$(dirname -- "$0")" && pwd -P)
source "$stage/common.sh"
mode=apply
case "${1:-}" in '') ;; --check) mode=check ;; *) echo 'Usage: bash update.sh [--check]' >&2; exit 1 ;; esac
(cd "$stage" && sha256sum --quiet -c SHA256SUMS)
systemctl is-active --quiet "$service"
test -f "$live/package.json" && test -d "$live/node_modules" && test -f "$env_file"
for name in "${replaced[@]}"; do test -f "$live/$name" && test ! -L "$live/$name"; done
for name in "${added[@]}"; do test ! -L "$live/$name"; done
# Modules the new code imports must already be installed (recharge and membership packages).
for name in pointCredit.js membershipService.js membershipPolicy.js membershipSales.js config.js; do test -f "$live/$name"; done

# Each live file must be the build this package expects (before) or already this package's build (after),
# compared without whitespace. Anything else stops here with nothing changed.
for name in "${replaced[@]}" "${added[@]}"; do
  [ -f "$live/$name" ] || continue
  sum=$(code_sum "$live/$name")
  if [ "$sum" != "$(expected_sum before "$name")" ] && [ "$sum" != "$(expected_sum after "$name")" ]; then
    echo "BASELINE_MISMATCH: live $name is not the expected build; no live files changed" >&2
    exit 1
  fi
done
for name in "${replaced[@]}" "${added[@]}"; do
  [ "$(code_sum "$stage/runtime/$name")" = "$(expected_sum after "$name")" ]
  "$node" --input-type=module --check < "$stage/runtime/$name"
done
echo 'Live index.js, accountAuth.js and iap.js are the expected builds'

backup=$(mktemp -d /root/qingye-huawei-membership-backup.XXXXXX)
for name in "${replaced[@]}" "${added[@]}"; do
  if [ -f "$live/$name" ]; then cp -p "$live/$name" "$backup/$name"; fi
done
(cd "$backup" && sha256sum -- * > ORIGINAL_SHA256SUMS)

# Preflight copy of the whole runtime with the new modules on top; postgres must be able to read it.
preview=$(umask 022 && mktemp -d /tmp/qingye-huawei-membership-preflight.XXXXXX)
trap 'rm -rf -- "$preview"' EXIT
chmod 755 "$preview"
cp "$live"/*.js "$preview/"
cp "$stage/runtime"/*.js "$preview/"
cp "$live/package.json" "$preview/package.json"
ln -s "$live/node_modules" "$preview/node_modules"
mkdir "$preview/migrations"
cp "$stage/test-migrations"/*.sql "$preview/migrations/"
chmod -R a+rX "$preview"
# config.js needs the service environment at import; the check signs an IAP token but sends nothing.
systemd-run --quiet --wait --pipe -p EnvironmentFile="$env_file" -p WorkingDirectory="$preview" \
  "$node" "$stage/check.mjs"
# Delivery, renewal, refund and races against real PostgreSQL, in a new disposable database only.
systemd-run --quiet --wait --pipe -p User=postgres -p EnvironmentFile="$env_file" -p WorkingDirectory="$preview" \
  "$node" --input-type=module < "$stage/huawei-membership-pg-check.mjs"
echo "Backup: $backup"
if [ "$mode" = check ]; then echo 'PASS: preflight only; database and service unchanged'; exit 0; fi

# Transactional and rerunnable: two new tables and their grants for the service role.
for file in "${migrations[@]}"; do "${psql[@]}" < "$stage/migrations/$file" > /dev/null; done
test "$(tables_ready)" = true || { echo 'The service role cannot use the new tables; files not changed' >&2; exit 1; }

same=1
for name in "${replaced[@]}" "${added[@]}"; do cmp -s "$stage/runtime/$name" "$live/$name" || same=0; done
if [ "$same" -eq 1 ]; then echo 'Already installed; migration checked, no restart needed.'; exit 0; fi

changed=0
finish() {
  code=$?
  trap - EXIT
  rm -rf -- "$preview"
  if [ "$code" -ne 0 ] && [ "$changed" -eq 1 ]; then
    echo "Update failed; restoring files from $backup (database tables retained)" >&2
    if systemctl stop "$service" && [ "$(systemctl show "$service" -p MainPID --value)" = 0 ] && restore_files; then
      systemctl start "$service" && health || echo "Recovery needs attention: $backup" >&2
    else echo "Recovery failed; inspect service and backup: $backup" >&2; fi
  fi
  exit "$code"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
for name in "${replaced[@]}"; do cmp "$backup/$name" "$live/$name"; done
systemctl stop "$service"
changed=1
test "$(systemctl show "$service" -p MainPID --value)" = 0
owner=$(stat -c '%u:%g' "$live/index.js")
for name in "${replaced[@]}" "${added[@]}"; do
  if [ -f "$live/$name" ]; then
    cat "$stage/runtime/$name" > "$live/$name"
  else
    install -m 644 -o "${owner%%:*}" -g "${owner##*:}" "$stage/runtime/$name" "$live/$name"
  fi
  cmp "$stage/runtime/$name" "$live/$name"
done
systemctl start "$service"
health
pid=$(systemctl show "$service" -p MainPID --value)
restarts=$(systemctl show "$service" -p NRestarts --value)
# The new routes are mounted and need a session; point recharge still answers.
expect_401() {
  local status
  status=$(curl -q --proxy '' --noproxy '*' --silent --output /dev/null --write-out '%{http_code}' --max-time 5 "$@")
  test "$status" = 401 || { echo "Unexpected status $status for $*" >&2; return 1; }
}
expect_401 http://127.0.0.1:8080/v1/membership/huawei/config
expect_401 -X POST -H 'Content-Type: application/json' --data '{}' http://127.0.0.1:8080/v1/membership/huawei/deliver
expect_401 -X POST -H 'Content-Type: application/json' --data '{}' http://127.0.0.1:8080/v1/iap/credit
curl -q --proxy '' --noproxy '*' --fail --silent --max-time 10 https://qingye.icynol.com/health | json_ok
sleep 3
systemctl is-active --quiet "$service"
test "$(systemctl show "$service" -p MainPID --value)" = "$pid"
test "$(systemctl show "$service" -p NRestarts --value)" = "$restarts"
echo 'PASS: Huawei membership purchase installed'
echo "Manual rollback: bash $stage/rollback.sh $backup"
