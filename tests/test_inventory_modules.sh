#!/usr/bin/env bash
# Every dir under modules/ must have a modules/NAME
# mention in wiki/inventory/projects.md (#2432).
set -u
cd "$(dirname "$0")/.." || exit 1
inv=${INVENTORY:-wiki/inventory/projects.md}
fail=0
for d in modules/*/; do
  n=$(basename "$d")
  if ! grep -qE "modules/${n}([^A-Za-z0-9_-]|\$)" "$inv"; then
    echo "FAIL: modules/$n missing from $inv"
    fail=1
  fi
done
[ "$fail" = 0 ] && echo "PASS: every module is in $inv"
exit "$fail"
