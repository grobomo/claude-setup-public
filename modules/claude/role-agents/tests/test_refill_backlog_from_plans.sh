#!/bin/bash
# Offline tests for refill-backlog-from-plans.py (#999, phase 5 of
# #976). Fixture plans, fake board. S=path overrides the script.
# shellcheck disable=SC2034,SC2016  # RC, OUT are read in eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/refill-backlog-from-plans.py"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() {
  if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi
}
cat >"$T/board" <<'B'
#!/bin/bash
[ -e "$RT/board-fails" ] && { echo boom >&2; exit 1; }
cat "$RT/open" 2>/dev/null; true
B
chmod +x "$T/board"
mkdir "$T/plans"
fx() { # fx NAME STATUS PHASE1-TEXT
  cat >"$T/plans/$1.md" <<P
# Plan: fixture $1 (#500)

Status: $2

## Phases
1. First step. $3
2. Second step,
   continued on a second line.
3. Third step.

## Out of scope
P
}
export RT=$T PLANS_DIR=$T/plans STATE_DIR=$T/st
export BACKLOG_LIST=$T/backlog.md PLANNER_BACKLOG=$T/st/pb.md
export STANDING_STATE=$T/st/filed.json ROUTE_BOARD_CMD=$T/board
export PLANNER_WORKERS=2 PLANNER_NOW=1000000
printf '# backlog\n' >"$T/backlog.md"
r() { OUT=$(python3 -I "$S" "$@" 2>&1); RC=$?; }
n_entries() { grep -c '^## plan-' "$T/st/pb.md" 2>/dev/null || echo 0; }

fx fa "planned 2026-12-17." "(built: #10)"
r
chk "P1 dry run: phase 2 named, nothing written" '[[ $OUT == "would add plan-fa-2" ]] && [ ! -e "$T/st" ]'
r --apply
chk "P2 phase 1 built -> ONE entry, for phase 2" '[ $RC = 0 ] && [ "$(n_entries)" = 1 ] && grep -q "^## plan-fa-2$" "$T/st/pb.md"'
chk "P3 entry: title with key, source, Plan: line naming the plan" 'grep -q "^- title: fixture fa (#500 phase 2)$" "$T/st/pb.md" && grep -q "^- source: wiki/plans/fa.md$" "$T/st/pb.md" && grep -q "^Plan: Phase 2 of wiki/plans/fa.md (#500 phase 2).*Second step, continued on a second line" "$T/st/pb.md"'
chk "P4 tracked backlog.md untouched" '[ "$(cat "$T/backlog.md")" = "# backlog" ]'
OUT=$(STANDING_LIST=/dev/null STANDING_NOW=1 ROUTE_BOARD_CMD=$T/board python3 -I "$D/../../../tools/file-standing-card" 2>&1)
chk "P5 file-standing-card picks the planner entry up" '[[ $OUT == "would file plan-fa-2: fixture fa (#500 phase 2)" ]]'
cp "$T/st/pb.md" "$T/pb.before"
r --apply
chk "P6 cooldown: a run 0 min later does nothing" '[[ $OUT == cooldown* ]] && cmp -s "$T/st/pb.md" "$T/pb.before"'
PLANNER_NOW=$((1000000 + 600)) r --apply
chk "P6b stamp 10 min old: skipped" '[[ $OUT == cooldown* ]]'
PLANNER_NOW=$((1000000 + 1790)) r --apply
chk "P6c stamp 29 min 50 s old: runs (#1077)" '[[ $OUT != cooldown* ]]'
PLANNER_NOW=$((1000000 + 3600)) r --apply
chk "P7 entry already in the backlog -> none (no skip to phase 3)" '[[ $OUT == *"no unbuilt plan phase"* ]] && cmp -s "$T/st/pb.md" "$T/pb.before"'

rm -rf "$T/st"; rm "$T/plans/fa.md"
fx fd "done 2026-12-17 (all built)." ""
r --apply
chk "P8 Status done -> none" '[[ $OUT == *"no unbuilt plan phase"* ]] && [ "$(n_entries)" = 0 ]'
fx fd "SUPERSEDED by x.md" ""
r
chk "P9 Status superseded -> none" '[[ $OUT == *"no unbuilt plan phase"* ]]'

rm -rf "$T/st" "$T/plans"/*
fx fs "building: phase 1 and the heartbeat built (#9);
phase 2 not built." ""
r
chk "P10 Status paragraph 'phase 1 ... built' (2nd line 'not built') -> phase 2" '[[ $OUT == "would add plan-fs-2" ]]'
fx fs "building: phase 1 is not built yet." ""
r
chk "P11 'phase 1 is not built' -> phase 1" '[[ $OUT == "would add plan-fs-1" ]]'

rm -rf "$T/st" "$T/plans"/*
fx fb "planned" ""
echo "[Queued] #77 Some card (#500 phase 1)" >"$T/open"
r
chk "P12 open card names '#500 phase 1' -> none for that plan" '[[ $OUT == *"skip plan-fb-1: open card names #500 phase 1"* ]] && [[ $OUT != *"would add"* ]]'
echo "[Queued] #77 Some card (#500 phase 10)" >"$T/open"
r
chk "P13 '#500 phase 10' does not match phase 1" '[[ $OUT == "would add plan-fb-1" ]]'
rm "$T/open"; touch "$T/board-fails"
r --apply
chk "P14 board list fails: rc 1, nothing written, no stamp" '[ $RC = 1 ] && [ ! -e "$T/st/pb.md" ] && [ ! -e "$T/st/roles/planner/last-run" ]'
rm "$T/board-fails"

rm -rf "$T/st" "$T/plans"/*
for p in f1 f2 f3 f4 f5; do fx $p planned ""; done
printf '# b\n## h1\n- title: H1\nPlan: x\n' >"$T/backlog.md"
r --apply
chk "P15 2 workers, 1 open entry -> 2 added (cap = workers, #1083)" '[ "$(n_entries)" = 2 ]'
rm -rf "$T/st"; PLANNER_WORKERS=9 r --apply
chk "P16 5 unbuilt plans, 9 workers: cap follows workers, all 5 (#1083)" '[ "$(n_entries)" = 5 ]'
rm -rf "$T/st"; PLANNER_WORKERS=3 r --apply
chk "P16b 3 workers, 5 plans, room min(6,3): 3 per run" '[ "$(n_entries)" = 3 ]'
PLANNER_WORKERS=3 PLANNER_NOW=2000000 r --apply
chk "P16c next run adds the other 2" '[ "$(n_entries)" = 5 ] && [[ $(echo "$OUT" | grep -c ^added) = 2 ]]'
rm -rf "$T/st"; PLANNER_WORKERS=1 r --apply
chk "P17 1 worker, 1 open entry -> 1 added (target 2)" '[ "$(n_entries)" = 1 ]'
rm -rf "$T/st"; printf '## h2\n- title: H2\nPlan: y\n' >>"$T/backlog.md"; PLANNER_WORKERS=1 r --apply
chk "P18 open entries >= 2x workers -> nothing to do" '[[ $OUT == *"nothing to do"* ]] && [ ! -e "$T/st/pb.md" ]'
mkdir -p "$T/st"; echo '{"backlog:h1": 1, "backlog:h2": 1}' >"$T/st/filed.json"; PLANNER_WORKERS=1 r --apply
chk "P19 filed entries do not count as open" '[ "$(n_entries)" = 1 ]'
rm -rf "$T/st"; mkdir -p "$T/st"; touch "$T/st/STOP-ALL"; r --apply
chk "P20 STOP-ALL: skip" '[[ $OUT == *STOP-ALL* ]] && [ ! -e "$T/st/pb.md" ]'
rm -rf "$T/st"
fx f1 planned "@someone ping"; PLANNER_WORKERS=3 r --apply
chk "P21 @mentions stripped from the entry" 'grep -q "^Plan: Phase 1 of wiki/plans/f1.md" "$T/st/pb.md" && ! grep -q "@someone" "$T/st/pb.md"'
printf "# b\n" >"$T/backlog.md"; rm -rf "$T/st"; PLANNER_WORKERS=1 r --apply; PLANNER_WORKERS=3 PLANNER_NOW=1000060 r --apply
chk "P22 within cooldown: skipped" '[[ $OUT == cooldown* ]]'
PLANNER_WORKERS=3 PLANNER_NOW=1000060 r --apply --starved
chk "P23 --starved skips the cooldown, adds entries, restamps" '[[ $OUT == added* ]] && [ "$(cat "$T/st/roles/planner/last-run")" = 1000060 ]'
touch "$T/st/STOP-ALL"; PLANNER_WORKERS=3 r --apply --starved
chk "P24 --starved still honours STOP-ALL" '[[ $OUT == *STOP-ALL* ]]'
J=$T/st/roles/planner/journal
rm -rf "$T/st"; printf '# b\n' >"$T/backlog.md"; PLANNER_WORKERS=3 r --apply
chk "P25 run writes one journal: ok, added N" '[ "$(ls $J | wc -l)" = 1 ] && grep -q "\"status\": \"ok\"" $J/* && grep -q "added [0-9] cards" $J/*'
PLANNER_NOW=1000060 r --apply
chk "P26 cooldown skip journals too" '[ "$(ls $J | wc -l)" = 2 ] && grep -lq cooldown $J/*'
r
chk "P27 dry run writes no journal" '[ "$(ls $J | wc -l)" = 2 ]'
touch "$T/board-fails"; PLANNER_NOW=1000000 r --apply --starved; rm "$T/board-fails"
chk "P28 board failure: status failed with blocker" '[ $RC = 1 ] && grep -lq "\"failed\"" $J/*'
for i in $(seq 60); do PLANNER_NOW=1000060 r --apply; done
chk "P29 prune keeps newest 50" '[ "$(ls $J | wc -l)" = 50 ]'
AV=$D/../../comms-app
OUT=$(python3 -I -c "
import sys,time; sys.path.insert(0,'$AV'); import agents_view as v
a=[x for x in v.AGENTS if x['name']=='planner'][0]
print(v.agent_view(a,'$T/st',time.time())['state'])")
chk "P30 agents_view reads the journal as a real state" '[[ $OUT == ok ]]'
echo "passed $P failed $F"; [ "$F" = 0 ]
