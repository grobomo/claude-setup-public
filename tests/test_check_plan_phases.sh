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
printf 'Status: planned 2026-12-17\n\n## Phases\n\n' > "$P/noitems.md"
printf 'Status: planned x\n\n## Phases\n\nNo worker card comes from it.\n' > "$P/prose.md"
printf 'Status: building: q\n\n## Phases\n\n1b. **B** sub\n2. next\n' > "$P/sub.md"
printf 'Status: building: y\n\n## Notes\n\n1. not phases\n' > "$P/nohead.md"
printf 'Status: building: z\n\n## Phases\n\n## Other\n\n1. wrong section\n' > "$P/wrongsec.md"
out=$(c "$T"); rc=$?
[ $rc -eq 0 ] && ok "default mode exits 0" || no "default mode exits 0"
for n in noitems nohead wrongsec; do
  echo "$out" | grep -q "WARN wiki/plans/$n.md" && ok "warns: $n" || no "warns: $n"
done
echo "$out" | grep -qE 'good.md|done.md|parked.md|prose.md|sub.md' && no "only open misses listed" || ok "only open misses listed"
out=$(c --strict "$T"); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q 'FAIL wiki/plans/noitems.md' && ok "strict fails" || no "strict fails"
printf 'Status: Planned\n\n## Phases (each one card)\n\n1. a\n' > "$P/noitems.md"
rm "$P/nohead.md" "$P/wrongsec.md"
c --strict "$T" >/dev/null && ok "heading suffix and case ok" || no "heading suffix and case ok"
# #1443: an unknown first Status word fails in both modes
printf 'Status: reviewed x\n\n## Cards\n\n1. a\n' > "$P/rev.md"
out=$(c --strict "$T"); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q 'FAIL wiki/plans/rev.md' && ok "reviewed w/o Phases fails (strict)" || no "reviewed w/o Phases fails (strict)"
printf 'Status: proposed x, fresh-subagent review done\n\n## Cards\n\n1. a\n' > "$P/prop.md"
out=$(c --strict "$T"); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q 'FAIL wiki/plans/prop.md' && ok "proposed w/o Phases fails (strict)" || no "proposed w/o Phases fails (strict)"
out=$(c "$T"); rc=$?
[ $rc -eq 0 ] && echo "$out" | grep -q 'WARN wiki/plans/prop.md' && ok "proposed w/o Phases warns (default)" || no "proposed w/o Phases warns (default)"
# #1453: unreviewed proposed is open too: no Phases fails --strict; built is not open
printf 'Status: proposed x\n\n## Cards\n\n1. a\n' > "$P/prop2.md"
printf 'Status: built x\n\nno phases\n' > "$P/built.md"
out=$(c --strict "$T"); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q 'FAIL wiki/plans/prop2.md' && ok "unreviewed proposed w/o Phases fails (strict)" || no "unreviewed proposed w/o Phases fails (strict)"
echo "$out" | grep -q built.md && no "built plan passes" || ok "built plan passes"
rm "$P/prop2.md" "$P/built.md"
printf 'Status: wip x\n' > "$P/wip.md"
out=$(c "$T"); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q "FAIL wiki/plans/wip.md: unknown Status word 'wip'" && ok "Status: wip fails" || no "Status: wip fails"
rm "$P/wip.md" "$P/rev.md" "$P/prop.md"

# #1446: the plans that had only a Cards section keep a Phases list the planner parses
for n in alarm-agent deploy-agent label-processes new-customer-deploy review-queue-agent worker-busy-watch; do
  f=$D/wiki/plans/$n.md
  sec=$(sed -n '/^## Phases/,/^## /p' "$f" | grep -cE '^[0-9]+[a-z]?\. ')
  [ "$sec" -ge 1 ] && ok "real plan has Phases items: $n" || no "real plan has Phases items: $n"
done

# #1483: a phase marked Done/built/merged without #N warns; with #N or mid-prose it does not
printf 'Status: building: x\n\n## Phases\n\n0. Done 2026-12-17 (see above)\n1. **Built** x\n2. built: #12\n3. Merged in #7\n4. Needs a done-when check\n' > "$P/mark.md"
out=$(c "$T"); rc=$?
echo "$out" | grep -q 'mark.md: phase 0 says' && ok "warns: Done date without #N" || no "warns: Done date without #N"
echo "$out" | grep -q 'mark.md: phase 1 says' && ok "warns: bold Built without #N" || no "warns: bold Built without #N"
echo "$out" | grep -qE 'mark.md: phase [234]' && no "no warn: #N or mid-prose" || ok "no warn: #N or mid-prose"
echo "$out" | grep -q '^ok' && no "mark warn is not ok" || ok "mark warn is not ok"
[ $rc -eq 0 ] && ok "mark warn exits 0" || no "mark warn exits 0"
rm "$P/mark.md"
# #3430: two '## Phases' headings fail in both modes and name the file
printf 'Status: building: x\n\n## Phases\n\n1. a\n\n## Phases\n\n1. b\n' > "$P/twice.md"
out=$(c "$T"); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q 'FAIL wiki/plans/twice.md' && ok "two Phases headings fail" || no "two Phases headings fail"
rm "$P/twice.md"
real=$(grep -c '^## Phases' "$D"/wiki/plans/*.md | grep -vE ':[01]$')
[ -z "$real" ] && ok "real plans: at most one Phases heading" || no "real plans: $real"
M=$D/tools/run-mutation
if [ -x "$M" ] && [ -z "$CPP_MUT" ]; then
  r2=$("$M" tools/check-plan-phases.py 'EXTRA_OPEN = {"proposed"}' 'EXTRA_OPEN = set()' -- env CPP_MUT=1 bash tests/test_check_plan_phases.sh 2>&1)
  echo "$r2" | grep -q '^CAUGHT' && ok "mutation: proposed rule caught" || no "mutation: proposed rule caught"
  r=$("$M" tools/check-plan-phases.py "(phases(text) or sec.group(1).strip())" "phases(text)" -- env CPP_MUT=1 bash tests/test_check_plan_phases.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: prose rule caught" || no "mutation: prose rule caught"
  r=$("$M" tools/check-plan-phases.py 'if nph > 1:' 'if False:' -- env CPP_MUT=1 bash tests/test_check_plan_phases.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: heading count caught" || no "mutation: heading count caught"
  r=$("$M" tools/check-plan-phases.py "if MARK.search(item) and not pl.BUILT.search(item):" "if False:" -- env CPP_MUT=1 bash tests/test_check_plan_phases.sh 2>&1)
  echo "$r" | grep -q '^CAUGHT' && ok "mutation: phase-mark check caught" || no "mutation: phase-mark check caught"
fi
exit $fail
