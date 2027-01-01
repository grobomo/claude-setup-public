#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4646: the days the terms page promises for the action log and page-text
# files must equal retention_days in every consent profile.
cd "$(dirname "$0")/.." || exit 1
T=${TERMS_FILE:-wiki/legal/terms-and-risks.md}
P=${PROFILE_DIR:-wiki/legal/consent-profiles}
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
bad() { echo "FAIL  $1"; fail=$((fail+1)); }
n=0
for f in "$P"/*.json; do
  [ -e "$f" ] || continue
  n=$((n+1))
  d=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["retention_days"])' "$f" 2>/dev/null)
  case "$d" in ''|*[!0-9]*) bad "$f: no numeric retention_days"; continue ;; esac
  for item in 'Action log' 'Page-text files'; do
    line=$(grep -F -- "**$item**" "$T" | head -1)
    if grep -qE "\($d days in the current profiles\)" <<<"$line"; then
      ok "$item promises $d days ($(basename "$f"))"
    else bad "$item line does not say ($d days in the current profiles) for $(basename "$f")"; fi
  done
done
[ "$n" -gt 0 ] || bad "no consent profiles found in $P"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
