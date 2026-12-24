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
# Modules the new code imports must already be installed.
for name in pointCredit.js accountAuth.js membershipPolicy.js membershipSales.js config.js; do test -f "$live/$name"; done

# Each live file must be the build this package expects (before) or already this package's build (after),
# compared without whitespace. Anything else stops here with nothing changed.
for name in "${replaced[@]}"; do
  [ -f "$live/$name" ] || continue
  sum=$(code_sum "$live/$name")
  if [ "$sum" != "$(expected_sum before "$name")" ] && [ "$sum" != "$(expected_sum after "$name")" ]; then
    echo "BASELINE_MISMATCH: live $name is not the expected build; no live files changed" >&2
    exit 1
  fi
done
for name in "${replaced[@]}"; do
  [ "$(code_sum "$stage/runtime/$name")" = "$(expected_sum after "$name")" ]
  "$node" --input-type=module --check < "$stage/runtime/$name"
done
echo 'Live index.js, iap.js, huaweiMembership.js and membershipService.js are the expected builds'

backup=$(mktemp -d /root/qingye-huawei-offer-backup.XXXXXX)
for name in "${replaced[@]}"; do
  if [ -f "$live/$name" ]; then cp -p "$live/$name" "$backup/$name"; fi
done
(cd "$backup" && sha256sum -- * > ORIGINAL_SHA256SUMS)

# Preflight copy of the whole runtime with the new modules on top; postgres must be able to read it.
preview=$(umask 022 && mktemp -d /tmp/qingye-huawei-offer-preflight.XXXXXX)
trap 'rm -rf -- "$preview"' EXIT
chmod 755 "$preview"
cp "$live"/*.js "$preview/"
cp "$stage/runtime"/*.js "$preview/"
cp "$live/package.json" "$preview/package.json"
ln -s "$live/node_modules" "$preview/node_modules"
mkdir "$preview/migrations"
cp "$stage/test-migrations"/*.sql "$preview/migrations/"
chmod -R a+rX "$preview"
# config.js needs the service environment at import; the check signs an offer with the IAP key but sends nothing.
systemd-run --quiet --wait --pipe -p EnvironmentFile="$env_file" -p WorkingDirectory="$preview" \
  "$node" "$stage/check.mjs"
# Delivery at the promotion price, renewal, refund and races against real PostgreSQL, in a new disposable database only.
systemd-run --quiet --wait --pipe -p User=postgres -p EnvironmentFile="$env_file" -p WorkingDirectory="$preview" \
  "$node" --input-type=module < "$stage/huawei-membership-pg-check.mjs"
echo "Backup: $backup"
if [ "$mode" = check ]; then echo 'PASS: preflight only; service unchanged'; exit 0; fi

same=1
for name in "${replaced[@]}"; do cmp -s "$stage/runtime/$name" "$live/$name" || same=0; done
if [ "$same" -eq 1 ]; then echo 'Already installed; no restart needed.'; exit 0; fi

changed=0
finish() {
  code=$?
  trap - EXIT
  rm -rf -- "$preview"
  if [ "$code" -ne 0 ] && [ "$changed" -eq 1 ]; then
    echo "Update failed; restoring files from $backup" >&2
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
for name in "${replaced[@]}"; do
  cat "$stage/runtime/$name" > "$live/$name"
  cmp "$stage/runtime/$name" "$live/$name"
done
systemctl start "$service"
health
pid=$(systemctl show "$service" -p MainPID --value)
restarts=$(systemctl show "$service" -p NRestarts --value)
# The new route is mounted and needs a session; the existing ones still answer.
expect_401() {
  local status
  status=$(curl -q --proxy '' --noproxy '*' --silent --output /dev/null --write-out '%{http_code}' --max-time 5 "$@")
  test "$status" = 401 || { echo "Unexpected status $status for $*" >&2; return 1; }
}
expect_401 http://127.0.0.1:8080/v1/membership/huawei/config
expect_401 -X POST -H 'Content-Type: application/json' --data '{}' http://127.0.0.1:8080/v1/membership/huawei/offer
expect_401 -X POST -H 'Content-Type: application/json' --data '{}' http://127.0.0.1:8080/v1/membership/huawei/deliver
expect_401 -X POST -H 'Content-Type: application/json' --data '{}' http://127.0.0.1:8080/v1/iap/credit
curl -q --proxy '' --noproxy '*' --fail --silent --max-time 10 https://qingye.icynol.com/health | json_ok
sleep 3
systemctl is-active --quiet "$service"
test "$(systemctl show "$service" -p MainPID --value)" = "$pid"
test "$(systemctl show "$service" -p NRestarts --value)" = "$restarts"
echo 'PASS: Huawei promotional offers installed'
echo "Manual rollback: bash $stage/rollback.sh $backup"
