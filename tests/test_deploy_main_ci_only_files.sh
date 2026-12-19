#!/usr/bin/env bash
# #1569: every modules/vps-builder file a GitHub workflow names runs
# in CI (or is FLEET_RE, applied by Ansible). deploy-main must never
# list one under "root installs these". Same filter as deploy-main:
# root = ROOT_RE minus NOROOT_RE minus FLEET_RE.
set -u
cd "$(dirname "$0")/.." || exit 1
eval "$(grep -E '^(ROOT_RE|FLEET_RE|NOROOT_RE)=' tools/deploy-main)"
fail=0; n=0
files=$(grep -ohE 'modules/vps-builder/[A-Za-z0-9_./-]+' \
  .github/workflows/*.yml | sort -u)
for f in $files; do
  [ -f "$f" ] || continue
  n=$((n + 1))
  root=$(echo "$f" | grep -E "$ROOT_RE" | grep -vE "$NOROOT_RE" \
    | grep -vE "$FLEET_RE")
  if [ -n "$root" ]; then
    echo "FAIL: $f is CI-only but deploy-main flags it as root"
    fail=1
  fi
done
[ "$n" -gt 0 ] || { echo "FAIL: no workflow-named files found"; exit 1; }
[ "$fail" = 0 ] && echo "PASS: $n CI-named vps-builder files not root"
exit "$fail"
