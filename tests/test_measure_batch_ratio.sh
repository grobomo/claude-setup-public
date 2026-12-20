#!/bin/bash
# Test tools/measure-batch-ratio (#1684). Run: bash tests/test_measure_batch_ratio.sh
T=$(dirname "$0")/../tools/measure-batch-ratio
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
NOW=$(date -d '2026-12-20 12:00:00' +%s)
fail=0
chk() { # name want got
  if [ "$2" = "$3" ]; then echo "ok $1"; else echo "FAIL $1: want $2 got $3"; fail=1; fi
}
P="merge-sweep: batch:"
cat > "$D/a.log" <<L
2026-12-20 10:00:00 $P built [1, 2, 3, 4] on abcdef123456, waiting for CI
2026-12-20 10:30:00 $P PR 1 merged in train order
2026-12-20 10:31:00 $P PR 2 merged in train order
2026-12-20 10:32:00 $P PR 3 merged in train order
garbage line
not-a-date $P PR 9 merged in train order
2026-13-45 99:99:99 $P PR 8 merged in train order
2026-12-20 10:33:00 $P built [x, y on bad
2026-12-10 10:00:00 $P built [5, 6] on old, waiting for CI
L
chk three-of-four 0.75 "$("$T" --now "$NOW" "$D/a.log")"
chk old-included 0.5 "$("$T" --now "$NOW" --hours 1000 "$D/a.log" | head -c4)"
printf '2026-12-20 10:00:00 other: nothing\n' > "$D/b.log"
chk none null "$("$T" --now "$NOW" "$D/b.log")"
: > "$D/c.log"
chk empty null "$("$T" --now "$NOW" "$D/c.log")"
chk stdin 0.75 "$("$T" --now "$NOW" < "$D/a.log")"
"$T" /nonexistent >/dev/null 2>&1; chk missing-file 2 "$?"
exit $fail
