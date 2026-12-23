#!/bin/bash
# #2412: modules/phase5/README.md names every file (units/ too,
# not __pycache__), and every `name` in it that looks like a
# part file of the module exists (no stale names).
D=$(cd "$(dirname "$0")/.." && pwd)
M=${PHASE5_DIR:-$D/modules/phase5}
r=$M/README.md
fail=0
[ -f "$r" ] || { echo "FAIL: README missing"; exit 1; }
for f in $(cd "$M" && find . -type f -not -path '*/__pycache__/*' -not -name README.md | sed 's#^\./##'); do
  b=${f##*/}
  grep -qF -- "\`$b\`" "$r" || { echo "FAIL: README does not name $f"; fail=1; }
done
for n in $(grep -oE '`[A-Za-z0-9_.-]+\.(py|sh|service|timer|template|json)`' "$r" | tr -d '`' | sort -u); do
  [ -n "$(find "$M" -name "$n" -not -path '*/__pycache__/*')" ] || { echo "FAIL: README names $n, which does not exist"; fail=1; }
done
[ $fail = 0 ] && echo "ok: README names every part, none stale"
exit $fail
