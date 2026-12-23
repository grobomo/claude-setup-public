#!/bin/bash
# Each rebuild-phase-N.md has one Status line; none is stale (#2431)
cd "$(dirname "$0")/.." || exit 1
fail=0
for n in 1 2 3 4 5 6 7 8; do
  f=wiki/plans/rebuild-phase-$n.md
  c=$(grep -c '^Status:' "$f")
  if [ "$c" != 1 ]; then echo "FAIL $f: $c Status lines"; fail=1; continue; fi
  s=$(grep '^Status:' "$f")
  if echo "$s" | grep -qi 'draft\|Nothing here is built'; then
    echo "FAIL $f: stale Status: $s" | cut -c1-120; fail=1
  fi
  case "$s" in *"#1728"*|*"decision 0169"*) ;; *)
    echo "FAIL $f: Status has no #1728 or decision link"; fail=1;; esac
done
[ $fail = 0 ] && echo "ok: 8 phase plan Status lines"
exit $fail
