#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2154  # checks are eval strings
# Tests for tools/route-merge-green-prs, part 2 (#324): the later cases (#1357 on).
# Split from test_route_merge_green_prs.sh (#1048: shellcheck cap); setup in lib/.
# shellcheck source=lib/merge-green-setup.sh
. "$(dirname "$0")/lib/merge-green-setup.sh"
reset
# #1357: one refresh at a time. two9 adds PR 9 (older, same gates as 12;
# CHK9 is its check rollup). slot SECS_AGO PR HEAD_BEFORE HEAD_AFTER
two9() {
  python3 -I - "$T/list.json" "$H" "${CHK9:-COMPLETED}" "${HD9:-$H}" "${RED9:-}" <<'PY'
import json,sys
p,h,st,hd=sys.argv[1:5]; c="COMPLETED" if sys.argv[5] else "-"
l=json.load(open(p)); a=dict(l[0], number=9, headRefName="claude3/900-y", headRefOid=hd)
a["statusCheckRollup"]=[{"__typename":"CheckRun","status":st,"conclusion":None if st!="COMPLETED" else ("FAILURE" if st==c else "SUCCESS")}]
json.dump([a]+l,open(p,"w"))
PY
  printf '[auto-review] no-blocking-findings (PR 9, head %s)\n' "${H:0:7}" >"$T/rv/pr-9-${H:0:12}-e3b0c442.md"
  export RP_JSON='[{"number":12,"changes":false},{"number":9,"changes":false}]'
}
slot() { printf '{"refresh":{"pr":"%s","head_before":"%s","head_after":"%s","at":%s}}' "$2" "$3" "$4" "$(( $(date +%s) - $1 ))" >"$T/st/merge-sweep.json"; }
upd() { grep -q "^pr update-branch $1 " "$T/gh.log" 2>/dev/null; }
reset; echo 3 >"$T/behind"; two9; go
t "#1357 two behind: only the older (9) is updated" 'upd 9 && ! upd 12 && grep -q "PR 12.*waits for the refresh slot (held by PR 9" <<<"$out"'
t "#1357 slot stored with the old head" 'grep -q "\"pr\": \"9\", \"head_before\": \"$H\"" "$T/st/merge-sweep.json"'
reset; echo 3 >"$T/behind"; two9; go --dry-run
t "#1357 dry run: says 9 takes the slot, no update" '! grep -q update-branch "$T/gh.log" && grep -q "PR 9.*would update the branch (takes the refresh slot)" <<<"$out"'
reset; echo 3 >"$T/behind"; CHK9=IN_PROGRESS HD9=$H2 two9; slot 60 9 "$H" ""; go
t "#1357 holder pending on its new head: 12 waits" '! upd 12 && grep -q "held by PR 9" <<<"$out"'
reset; echo 3 >"$T/behind"; CHK9=IN_PROGRESS two9; slot 60 9 "$H" ""; go
t "#1357 holder not refreshed yet: 12 waits" '! upd 12'
reset; echo 3 >"$T/behind"; slot 60 9 "$H" ""; go
t "#1357 holder merged/closed: 12 updated" 'upd 12'
reset; echo 3 >"$T/behind"; RED9=1 HD9=$H2 two9; slot 60 9 "$H" ""
RP_JSON='[{"number":12,"changes":false},{"number":9,"changes":true,"ask":"x"}]' go
t "#1357 holder CI finished red: slot frees" 'upd 12 && ! upd 9'
reset; echo 3 >"$T/behind"; CHK9=IN_PROGRESS HD9=$H2 two9; slot 60 9 "$H" "$H"; go
t "#1357 worker pushed over refreshed head: slot frees" 'upd 12'
reset; echo 3 >"$T/behind"; CHK9=IN_PROGRESS HD9=$H2 two9; slot 5500 9 "$H" ""; go
t "#1357 held over 90 min: slot frees" 'upd 12'
export RP_JSON='[{"number":12,"changes":false}]'

# #1523 livelock: PR 12 holds the slot, its CI went green, main moved
# again. refN COUNT: slot record for 12 with COUNT refreshes so far.
refN() { printf '{"refresh":{"pr":"12","head_before":"x","head_after":"%s","at":%s,"count":%s}}' "$H" "$(date +%s)" "$1" >"$T/st/merge-sweep.json"; }
printf 'tools/new-tool\n' >"$T/prf"; printf 'wiki/x.md\n' >"$T/mainf"
reset; echo 3 >"$T/behind"; refN 1; go
t "#1523 1st re-refresh: update again, count 2" 'upd 12 && ! merged && grep -q "\"count\": 2" "$T/st/merge-sweep.json"'
reset; echo 3 >"$T/behind"; refN 2; go
t "#1523 cap hit, no shared file: merged, no update" 'merged && ! upd 12 && grep -q "after 2 refreshes, but no shared file" <<<"$out"'
reset; echo 3 >"$T/behind"; refN 2; printf 'tools/new-tool\n' >"$T/mainf"; go
t "#1523 cap hit, shared file: update again" 'upd 12 && ! merged'
reset; echo 3 >"$T/behind"; slot 60 9 x x; printf 'wiki/x.md\n' >"$T/mainf"; go
t "#1523 other PR's count does not count for 12" 'upd 12 && ! merged && grep -q "\"count\": 1" "$T/st/merge-sweep.json"'
# #1527: 300 names = GitHub's compare cap, list may be partial
reset; echo 3 >"$T/behind"; refN 2; seq -f 'f%g' 300 >"$T/mainf"; go
t "#1527 300-file compare: refresh, not merge" 'upd 12 && ! merged'
reset; echo 3 >"$T/behind"; refN 2; echo CAPPED >"$T/mainf"; go
t "#1527 250+ commits (CAPPED): refresh, not merge" 'upd 12 && ! merged'
t "#1527 jq asks GitHub for the caps" 'grep -q "total_commits >= 250" "$T/gh.log"'
printf 'wiki/x.md\n' >"$T/mainf"
# replay: main moves during every CI run; the slot must advance
reset; echo 3 >"$T/behind"; n=0
for i in 1 2 3 4 5; do merged && break; n=$i; go; HD=$H; sed -i 's/"head_after": ""/"head_after": "'"$H"'"/' "$T/st/merge-sweep.json"; done
t "#1523 replay: holder merges by tick 3 (was never)" 'merged && [ $n -le 3 ]'

# #1363: one merge lock shared with hand-merge-pr
# #2466: hold the lock until go ends (a release file), not for a fixed time; 60 s cap
hold() { mkdir -p "${LOCK%/*}"; rm -f "$T/rel" "$T/held"; flock "$LOCK" bash -c 'touch "$2"; for _ in $(seq 1200); do [ -e "$1" ] && break; sleep 0.05; done' _ "$T/rel" "$T/held" & for _ in $(seq 1200); do [ -e "$T/held" ] && break; sleep 0.05; done; }
reset; hold; SWEEP_LOCK_WAIT=0 go; touch "$T/rel"; wait  # #1660: wait 0 = old try-lock
t "#1363 lock held: no merge" '[ $rc = 0 ] && ! merged'
t "#1363 lock held: logs busy" 'grep -q "merge-sweep: PR 12: merge lock busy after 0.0s, next tick" <<<"$out"'
reset; echo 3 >"$T/behind"; hold; SWEEP_LOCK_WAIT=0 go; touch "$T/rel"; wait
t "#1363 lock held, behind main: no update-branch" '! grep -q update-branch "$T/gh.log"'
# #1441: flakes run once per pass, then not again within 10 min
reset; rm -f "$T/flk.log"; touch "$T/flk.say"; go
t "#1441 flakes: ran once, rerun line logged" '[ "$(wc -l <"$T/flk.log")" = 1 ] && grep -q "flakes: rerun: run 9" <<<"$out" && ! grep -q "real: run 8" <<<"$out"'
t "#3236 flakes: CI_REPO handed over (o/p), env had none" '[ "$(cat "$T/flk.repo")" = o/p ]'
go
t "#1441 flakes: not again within 10 min" '[ "$(wc -l <"$T/flk.log")" = 1 ]'
python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["flakes_at"]-=601;json.dump(d,open(p,"w"))' "$T/st/merge-sweep.json"
go
t "#1441 flakes: again after 10 min" '[ "$(wc -l <"$T/flk.log")" = 2 ]'
rm -f "$T/flk.log"; go --dry-run
t "#1441 flakes: not in --dry-run" '[ ! -e "$T/flk.log" ]'
# flakes must fit in the sweep budget left (wake kills at 300 s)
reset; rm -f "$T/flk.log"; SWEEP_BUDGET=20 go
t "#1441 flakes: skip when sweep budget used up" '[ ! -e "$T/flk.log" ] && grep -q "flakes: skip, sweep budget used up" <<<"$out"'
rm -f "$T/flk.say"
# #3176: a failed flakes run names its cause (last stderr line)
cp "$T/bin/flk" "$T/bin/flk.ok"
printf '#!/bin/sh\necho "warn" >&2\necho "gh api failed: HTTP 404" >&2\nexit 1\n' >"$T/bin/flk"
reset; go
t "#3176 flakes: rc 1 names stderr cause" 'grep -q "flakes: rerun-network-flakes rc 1: gh api failed: HTTP 404" <<<"$out"'
printf '#!/bin/sh\nexit 1\n' >"$T/bin/flk"
reset; go
t "#3176 flakes: empty stderr keeps bare rc" 'grep -q "flakes: rerun-network-flakes rc 1$" <<<"$out"'
cp "$T/bin/flk.ok" "$T/bin/flk"

reset; go
t "#1363 lock free: merged" 'merged && ! grep -q "lock busy" <<<"$out"'

# #1454: the slot holder merges -> "slot cycle N min (PR P)", fixed clock
reset
printf '{"refresh":{"pr":"12","head_before":"x","head_after":"","at":1000000000}}' >"$T/st/merge-sweep.json"
SWEEP_NOW=1000001500 go
t "#1454 slot holder merged: cycle 25 min logged" 'merged && grep -q "merge-sweep: slot cycle 25 min (PR 12)" <<<"$out"'
reset; go
t "#1454 no slot held: no cycle line" 'merged && ! grep -q "slot cycle" <<<"$out"'
reset
printf '{"refresh":{"pr":"9","head_before":"x","head_after":"","at":1000000000}}' >"$T/st/merge-sweep.json"
SWEEP_NOW=1000001500 go
t "#1454 other PR held the slot: no cycle line" '! grep -q "slot cycle" <<<"$out"'

# #1549: PRIORITY hold: an overlapping PR waits, a disjoint one merges
pri() { mkdir -p "$T/st/merge-batch"; printf '{"prs":[7],"files":["tools/hot"],"since":%s}' "$(( $(date +%s) - $1 ))" >"$T/st/merge-batch/PRIORITY"; }
reset; pri 60; echo tools/hot >"$T/prfiles.txt"; go
t "#1549 priority: overlapping PR waits" '[ $rc = 0 ] && ! merged && grep -q "waits for batch \[7\]" <<<"$out"'
reset; pri 60; echo wiki/y.md >"$T/prfiles.txt"; go
t "#1549 priority: disjoint PR merges" 'merged'
reset; pri 2760; echo tools/hot >"$T/prfiles.txt"; go
t "#1549 priority 46 min old: ignored, merges, removed" 'merged && [ ! -e "$T/st/merge-batch/PRIORITY" ]'
rm -rf "$T/st/merge-batch" "$T/prfiles.txt"

# #1583: default REFRESH_CAP 0: behind + no shared file merges at once
unset REFRESH_CAP
reset; echo 3 >"$T/behind"; printf 'wiki/x.md\n' >"$T/mainf"; go
t "#1583 cap 0 + disjoint: merged, no update" 'merged && ! upd 12'
reset; echo 3 >"$T/behind"; printf 'tools/new-tool\n' >"$T/mainf"; go
t "#1583 cap 0 + overlap: refresh" 'upd 12 && ! merged'
reset; echo 3 >"$T/behind"; echo CAPPED >"$T/mainf"; go
t "#1583 cap 0 + unreadable: refresh" 'upd 12 && ! merged'
printf 'wiki/x.md\n' >"$T/mainf"; export REFRESH_CAP=2

# #1646: board verify fails after a merge -> one alert, not just a log
reset
echo '{"body":"## How to test\n\n1. Open the app.\nTap ok if it works, problem if not."}' >"$T/body.json"
BOARD_RC=2 go
t "#1646 verify fails: one verify-failed alert" '[ "$(grep -c "^add-local alert #324 merged, board verify failed " "$T/say.log")" = 1 ]'
# #2801: a traceback logs its first and last line
reset; echo '{"body":"## How to test\n\n1. Open the app.\nTap ok if it works, problem if not."}' >"$T/body.json"
BOARD_RC=1 BOARD_VERR='Traceback (most recent call last):\n  File "x", line 1\n    a\n  File "y", line 2\n    b\nValueError: bad\n' go
t "#2801 traceback: first and last line logged" 'grep -q "Traceback (most recent call last): ... ValueError: bad" <<<"$out"'
reset; echo '{"body":"## How to test\n\n1. Open the app.\nTap ok if it works, problem if not."}' >"$T/body.json"
BOARD_RC=2 BOARD_VERR='board: #2787: secretary say refused the test steps (nothing moved): Traceback (most recent call last):\n  File "a", line 1\n    a\n  File "b", line 2\n    b\nValueError: bad\n' go
t "#2801 prefixed traceback header: cause and last line logged" 'grep -q "nothing moved" <<<"$out" && grep -q "ValueError: bad" <<<"$out"'
reset; echo '{"body":"## How to test\n\n1. Open the app.\nTap ok if it works, problem if not."}' >"$T/body.json"
BOARD_RC=1 BOARD_VERR='board: one line' go
t "#2801 one-line error: as before" 'grep -q "failed (rc 1): board: one line" <<<"$out"'
reset; echo '{"body":"## How to test\n\n1. Open the app."}' >"$T/body.json"; go
t "#1646 verify ok: no alert" '! grep -q add-local "$T/say.log" 2>/dev/null'

# #1760: worker sub-card PR "#M ... (part of #N)", M != N -> verify
reset; sed -i 's|"number":12,|"number":12,"title":"#324 Sub step (part of #300)",|' "$T/list.json"; go
t "#1760 worker #M (part of #N): verify M, not N" 'merged && grep -q "^verify 324 " "$T/board.log" && ! grep -q "^verify 300" "$T/board.log"'
# #1760 self-heal: merged in 24 h under the old skip, card still open
NOW=$(date -u +%Y-%m-%dT%H:%M:%SZ); OLD=$(date -u -d "-30 hours" +%Y-%m-%dT%H:%M:%SZ)
heal() {
  reset; echo '[]' >"$T/list.json"; rm -f "$T/sp.log"
  echo '[{"number":1557,"title":"#1755 A (part of #1728)","mergedAt":"'"$NOW"'"},{"number":1551,"title":"#1751 B (part of #1751)","mergedAt":"'"$NOW"'"},{"number":1559,"title":"#1757 C (part of #1728)","mergedAt":"'"$NOW"'"},{"number":1500,"title":"#1700 D (part of #1728)","mergedAt":"'"$OLD"'"},{"number":1560,"title":"#1758 E (part of #1728)","mergedAt":"'"$NOW"'"},{"number":1561,"title":"#1759 F (part of #1728)","mergedAt":"'"$NOW"'"},{"number":1562,"title":"#1761 G (part of #1728)","mergedAt":"'"$NOW"'"}]' >"$T/merged.json"
  echo '[{"number":1755,"status":"Now"},{"number":1751,"status":"Now"},{"number":1757,"status":"Verify"},{"number":1700,"status":"Now"},{"number":1759,"status":"Pending approval"},{"number":1761,"status":"Waiting on user"}]' >"$T/cards.json"
}
heal; SCAN_SAY=1 go
t "#1760 heal: open lead card verified, one log line" 'grep -q "^verify 1755 " "$T/board.log" && [ "$(grep -c "self-heal (#1760)" <<<"$out")" = 1 ]'
t "#1760 heal: M == N, in Verify, >24 h, closed: untouched" '! grep -Eq "^verify (1751|1757|1700|1758)" "$T/board.log"'
t "#2079 heal: Pending approval / Waiting on user: no verify" '! grep -Eq "^verify (1759|1761)" "$T/board.log"'
t "#2079 scan: hourly steps-to-pending --scan --fix, logged" 'grep -qx -- "--scan --fix -R o/p" "$T/sp.log" && grep -q "steps scan (#2079)" <<<"$out"'
rm -f "$T/board.log"; python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["heal_at"]=0;json.dump(d,open(p,"w"))' "$T/st/merge-sweep.json"; go
t "#1760 heal: a second sweep does nothing" '! grep -q "^verify" "$T/board.log" 2>/dev/null && ! grep -q "self-heal" <<<"$out"'
heal; go --dry-run
t "#1760 heal: dry run does nothing" '! grep -q "^verify" "$T/board.log" 2>/dev/null'

# #1837: green CI + no files = change already on main: close once, verify
reset; echo '[]' >"$T/files.json"; go
t "#1837 empty PR: comment via secretary naming the merge base, close has no --comment" '[ $rc = 0 ] && ! merged && grep -q "^say --no-ask --as L4 router o/p#12 Merge sweep: closed, already on main.*merge base abc1234def56" "$T/say.log" && grep -qx "pr close 12 -R o/p" "$T/gh.log"'
t "#1837 empty PR: card goes to Verify like a merge" 'grep -q "^verify 324 " "$T/board.log"'
t "#1837 empty PR: log line, not 'cannot decide'" 'grep -q "PR 12 (#324, claude3): empty diff, closed" <<<"$out" && ! grep -q "cannot decide" <<<"$out"'
reset; echo '[]' >"$T/files.json"; go --dry-run
t "#1837 empty PR, dry run: nothing closed or verified" '! grep -q "^pr close" "$T/gh.log" && ! grep -q "^verify" "$T/board.log" 2>/dev/null && grep -q "would close" <<<"$out"'
reset; echo '[]' >"$T/files.json"; ci failure; go
t "#1837 empty PR, red CI: not closed" '! grep -q "^pr close" "$T/gh.log"'
reset; echo '[]' >"$T/files.json"; touch "$T/close.rc"; go
t "#1837 empty PR, close fails: no verify, retry next tick" '! grep -q "^verify" "$T/board.log" 2>/dev/null && grep -q "close failed" <<<"$out"'
reset; echo '[]' >"$T/files.json"; SAY_RC=1 go
t "#1837 empty PR, secretary fails: not closed, no verify" '! grep -q "^pr close" "$T/gh.log" && ! grep -q "^verify" "$T/board.log" 2>/dev/null && grep -q "comment failed" <<<"$out"'
reset; echo 'not json' >"$T/files.json"; go
t "#1837 unreadable files: rc 2 path, not closed (#1605)" '! grep -q "^pr close" "$T/gh.log" && ! grep -q "^verify" "$T/board.log" 2>/dev/null'

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
