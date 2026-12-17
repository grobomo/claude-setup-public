#!/bin/bash
# #1075: tests for tools/check-plan-phases
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
P=$T/wiki/plans; mkdir -p "$P"
printf 'Status: building: x\n\n## Phases\n\n1. **A** one\n' > "$P/good.md"
printf 'Status: done 2026-12-01\n\nno phases\n' > "$P/done.md"
printf 'Status: parked: later\n' > "$P/parked.md"
c() { bash "$D/tools/check-plan-phases" "$@"; }
out=$(c "$T"); rc=$?
[ $rc -eq 0 ] && echo "$out" | grep -q '^ok' && ok "good tree passes" || no "good tree passes"
printf 'Status: planned 2026-12-17\n\n## Phases\n\nsome prose only\n' > "$P/noitems.md"
printf 'Status: building: y\n\n## Notes\n\n1. not phases\n' > "$P/nohead.md"
printf 'Status: building: z\n\n## Phases\n\n## Other\n\n1. wrong section\n' > "$P/wrongsec.md"
out=$(c "$T"); rc=$?
[ $rc -eq 0 ] && ok "default mode exits 0" || no "default mode exits 0"
for n in noitems nohead wrongsec; do
  echo "$out" | grep -q "WARN wiki/plans/$n.md" && ok "warns: $n" || no "warns: $n"
done
echo "$out" | grep -qE 'good.md|done.md|parked.md' && no "only open misses listed" || ok "only open misses listed"
out=$(c --strict "$T"); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q 'FAIL wiki/plans/noitems.md' && ok "strict fails" || no "strict fails"
printf 'Status: Planned\n\n## Phases (each one card)\n\n1. a\n' > "$P/noitems.md"
rm "$P/nohead.md" "$P/wrongsec.md"
c --strict "$T" >/dev/null && ok "heading suffix and case ok" || no "heading suffix and case ok"
exit $fail
