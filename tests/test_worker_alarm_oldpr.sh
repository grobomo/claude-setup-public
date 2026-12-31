#!/bin/bash
# tools/worker-alarm: OLD PR, approved heads, gh cwd and cache.
# Split from test_worker_alarm.sh (shellcheck cap, #1994).
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/worker-alarm-lib.sh"

echo "== OLD PR (#1067)"
# prs N BRANCH AGE_H: one open PR created AGE_H h before NOW
prs() { printf '[{"number":%s,"headRefName":"%s","createdAt":"%s","updatedAt":"%s"}]' \
  "$1" "$2" "$(iso $((NOW-$3*3600)))" "$(iso $((NOW-60)))" >"$T/prs.json"; }
reset; hb busy; prs 813 claude4/1067-x 5; run
chk "O1 created 5 h ago, updated 1 min ago: OLD PR" 'has "OLD PR: #1067 PR 813 open 5 h (limit 4)"'
reset; hb busy; prs 813 claude4/1067-x 3; run
chk "O2 created 3 h ago: none" '! has "OLD PR"'
reset; hb busy; prs 813 main-fix 9; run
chk "O3 manager branch, 9 h, no .ok: manager OLD PR (#2027)" 'has "OLD PR: manager PR 813 open 9 h (limit 4) reason no-ok" && ! has "#"'
reset; hb busy; prs 813 claude/2018-second-channel 9; run
chk "O3b claude/NNN branch is the manager's too" 'has "OLD PR: manager PR 813 open 9 h"'
reset; hb busy; prs 813 adr-0164-keep 3; run
chk "O3c manager PR under the limit: none" '! has "OLD PR"'
reset; hb busy; prs 813 claude4/1067-x 5; run
FIRST=$OUT; NOW=$((T0+3600)); hb busy; prs 813 claude4/1067-x 6; run show
chk "O4 hour later: text changed" '[ "$OUT" != "$FIRST" ] && has "open 6 h"'
# #2663: a draft is a hold; not an OLD PR
reset; hb busy; prs 813 claude4/1067-x 9
sed -i 's/"createdAt"/"isDraft":true,"createdAt"/' "$T/prs.json"; run
chk "O5 draft 9 h: held on purpose, no OLD PR (#2663)" '! has "OLD PR"'
cat >"$T/key.py" <<'PY'
import importlib.machinery, os, sys
ld = importlib.machinery.SourceFileLoader("co", sys.argv[1])
m = ld.load_module()
print("\n".join(sorted(m.worker_checks())))
PY
CO=$D/modules/claude/office-watchdog/check-office.py
reset; hb busy; prs 813 claude4/1067-x 5; K1=$(WORKER_ALARM_CMD="python3 $S show" ALARM_NOW=$NOW python3 -I "$T/key.py" "$CO")
NOW=$((T0+3600)); hb busy; prs 813 claude4/1067-x 6
K2=$(WORKER_ALARM_CMD="python3 $S show" ALARM_NOW=$NOW python3 -I "$T/key.py" "$CO")
OUT="$K1 | $K2"
chk "O5 two checks 1 h apart: same watchdog key" '[ -n "$K1" ] && grep -q "OLD PR" <<<"$K1" && [ "$K1" = "$K2" ]'
reset; hb busy; ALARM_PRS_CMD=false run
chk "O6 gh fails: quiet" '[ -z "$OUT" ]'
# #1358, #1425: an approved head (.ok) waits in the merge queue: a state, no alarm
export REVIEW_DIR=$T/reviews; mkdir -p "$REVIEW_DIR"
prh() { printf '[{"number":813,"headRefName":"claude4/1067-x","headRefOid":"%s","createdAt":"%s"}]' \
  "$2" "$(iso $((NOW-$1*3600)))" >"$T/prs.json"; }
H1=aaaaaaaaaaaabbbbbbbbbbbbbbbbbbbbbbbbbbbb; H0=cccccccccccc0000000000000000000000000000
touch "$REVIEW_DIR/pr-813-aaaaaaaaaaaa.ok"
reset; hb busy; prh 5 $H1; run
chk "O7 5 h, .ok for head: queue state, no alarm" '[ -z "$OUT" ]'
rm "$REVIEW_DIR/pr-813-aaaaaaaaaaaa.ok"; reset; hb busy; prh 5 $H1; run
chk "O8 5 h, no .ok: OLD PR" 'has "OLD PR: #1067 PR 813 open 5 h (limit 4)"'
touch "$REVIEW_DIR/pr-813-aaaaaaaaaaaa.ok"; reset; hb busy; prh 13 $H1; run
chk "O9 13 h, .ok: escalated as ok-wait (#1535)" 'has "open 13 h (limit 4) reason ok-wait ESCALATE (over 3x limit)"'
reset; hb busy; prh 5 $H0; run
chk "O10 .ok is for an older head: OLD PR" 'has "open 5 h (limit 4)"'
# #1522: .ok for an older head, same patch-id -> backlog; else OLD PR
rm -f "$REVIEW_DIR"/*.ok; touch "$REVIEW_DIR/pr-813-$(echo $H0|cut -c1-12).ok"
printf '#!/bin/sh\nexit 0\n' >"$T/carry-yes"; printf '#!/bin/sh\nexit 1\n' >"$T/carry-no"; chmod +x "$T"/carry-*
reset; hb busy; prh 5 $H1; ALARM_CARRY_CMD="$T/carry-yes" run
chk "O14 old-head .ok, same patch: queue state, no alarm" '[ -z "$OUT" ]'
reset; hb busy; prh 5 $H1; ALARM_CARRY_CMD="$T/carry-no" run
chk "O15 old-head .ok, other patch: OLD PR" 'has "OLD PR: #1067 PR 813"'
reset; hb busy; prh 5 $H1; run
chk "O16 old-head .ok, no git object: fail closed, OLD PR" 'has "OLD PR: #1067 PR 813"'
# #1526: 5 older .ok files; only the newest (by mtime, last by sha) carries
rm -f "$REVIEW_DIR"/*.ok
for s in 111111111111:400 222222222222:300 333333333333:200 444444444444:100; do
  touch -d "@$(( $(date +%s) - ${s#*:} ))" "$REVIEW_DIR/pr-813-${s%:*}.ok"; done
touch -d "@$(( $(date +%s) - 10 ))" "$REVIEW_DIR/pr-813-ffffffffffff.ok"
printf '#!/bin/sh\n[ "$1" = ffffffffffff ]\n' >"$T/carry-newest"; chmod +x "$T/carry-newest"
reset; hb busy; prh 5 $H1; ALARM_CARRY_CMD="$T/carry-newest" run
chk "O17 4+ old .ok, newest carries: no alarm" '[ -z "$OUT" ]'
rm -f "$REVIEW_DIR"/*.ok; touch "$REVIEW_DIR/pr-813-aaaaaaaaaaaa.ok"
reset; hb busy; prh 5 $H1; K1=$(WORKER_ALARM_CMD="python3 $S show" ALARM_NOW=$NOW python3 -I "$T/key.py" "$CO")
NOW=$((T0+3600)); hb busy; prh 6 $H1
K2=$(WORKER_ALARM_CMD="python3 $S show" ALARM_NOW=$NOW python3 -I "$T/key.py" "$CO")
chk "O11 (no alarm while queued): empty key both times" '[ -z "$K1" ] && [ -z "$K2" ]'
# #2027: approved manager PR: queue state, no alarm
reset; hb busy; printf '[{"number":813,"headRefName":"adr-0164-keep","headRefOid":"%s","createdAt":"%s"}]' "$H1" "$(iso $((NOW-5*3600)))" >"$T/prs.json"
touch "$REVIEW_DIR/pr-813-aaaaaaaaaaaa.ok"; run
chk "O3d manager PR 5 h with .ok: no alarm" '[ -z "$OUT" ]'
rm -f "$REVIEW_DIR"/*.ok
# two approved + one unapproved: only the unapproved one alarms
touch "$REVIEW_DIR/pr-1-dddddddddddd.ok" "$REVIEW_DIR/pr-2-eeeeeeeeeeee.ok"
reset; hb busy
printf '[{"number":1,"headRefName":"claude4/1-x","headRefOid":"%s","createdAt":"%s"},{"number":2,"headRefName":"claude4/2-x","headRefOid":"%s","createdAt":"%s"},{"number":3,"headRefName":"claude4/3-x","headRefOid":"%s","createdAt":"%s"}]' \
  dddddddddddd0 "$(iso $((NOW-6*3600)))" eeeeeeeeeeee0 "$(iso $((NOW-9*3600)))" ffffffffffff0 "$(iso $((NOW-5*3600)))" >"$T/prs.json"
run
chk "O12 2 approved + 1 not: one OLD PR only" '[ "$(grep -c . <<<"$OUT")" = 1 ] && has "OLD PR: #3 PR 3 open 5 h"'
reset; hb busy; prh 3 $H1; run
chk "O13 approved but under 4 h: quiet" '[ -z "$OUT" ]'
# #1535: one reason per OLD PR line; ESCALATE over 3 x the limit
# prx AGE_H EXTRA_JSON: PR 813 on head H1 with extra fields
prx() { printf '[{"number":813,"headRefName":"claude4/1067-x","headRefOid":"%s","createdAt":"%s"%s}]' \
  "$H1" "$(iso $((NOW-$1*3600)))" "$2" >"$T/prs.json"; }
RED=',"statusCheckRollup":[{"status":"COMPLETED","conclusion":"FAILURE"}]'
RUN=',"statusCheckRollup":[{"status":"IN_PROGRESS","conclusion":""}]'
rm -f "$REVIEW_DIR"/*.ok
reset; hb busy; prx 5 ""; run
chk "R1 no .ok at all: reason no-ok" 'has "(limit 4) reason no-ok" && ! has ESCALATE'
touch "$REVIEW_DIR/pr-813-$(echo $H0|cut -c1-12).ok"
reset; hb busy; prx 5 ""; ALARM_CARRY_CMD="$T/carry-no" run
chk "R2 .ok on an older head: reason moved" 'has "reason moved"'
reset; hb busy; prx 5 "$RED"; ALARM_CARRY_CMD="$T/carry-no" run
chk "R3 a check failed: reason ci-red" 'has "reason ci-red"'
reset; hb busy; prx 5 "$RUN"; ALARM_CARRY_CMD="$T/carry-no" run
chk "R4 a check still running: not ci-red (moved)" 'has "reason moved"'
reset; hb busy; prx 5 "$RED"',"mergeable":"CONFLICTING"'; run
chk "R5 conflict + red: reason dirty first" 'has "reason dirty"'
rm -f "$REVIEW_DIR"/*.ok
reset; hb busy; prx 12 ""; run
chk "R6 exactly 12 h (3x): no ESCALATE yet" 'has "open 12 h" && ! has ESCALATE'
reset; hb busy; prx 13 ""; run
chk "R7 13 h unapproved: no-ok ESCALATE" 'has "open 13 h (limit 4) reason no-ok ESCALATE (over 3x limit)"'
touch "$REVIEW_DIR/pr-813-aaaaaaaaaaaa.ok"
reset; hb busy; prx 11 ""; run
chk "R8 approved 11 h: still quiet (#1425)" '[ -z "$OUT" ]'
reset; hb busy; ALARM_OLDPR_HOURS=2 prx 7 ""; ALARM_OLDPR_HOURS=2 run
chk "R9 limit 2 h, approved 7 h: ok-wait ESCALATE" 'has "open 7 h (limit 2) reason ok-wait ESCALATE"'
rm -f "$REVIEW_DIR"/*
export REVIEW_DIR=$T/reviews0

echo "== OLD PR cwd and stale cache (#1283)"
# stub gh: fails unless its cwd is a git repo, like real gh
mkdir -p "$T/bin"
cat >"$T/bin/gh" <<'GH'
#!/bin/bash
git rev-parse --git-dir >/dev/null 2>&1 || { echo "not a git repository" >&2; exit 1; }
cat "$GH_JSON"
GH
chmod +x "$T/bin/gh"
export GH_JSON=$T/prs.json
nogh() { OUT=$(cd "$T" && env -u ALARM_PRS_CMD -u PUBLIC_REPO PATH="$T/bin:$PATH" ALARM_NOW=$NOW python3 "$S" "$@" 2>&1); RC=$?; }
reset; hb busy; prs 813 claude4/1067-x 5; nogh show
chk "C1 caller cwd outside the repo still lists PRs" 'has "OLD PR: #1067 PR 813"'
# gh now fails (bad JSON file path); cache written at NOW
GH_JSON=/nonexistent
NOW=$((T0+600)); hb busy; nogh show
chk "C2 gh fails, cache 10 min old: cached PR still shown" 'has "OLD PR: #1067" && ! has "check failing"'
NOW=$((T0+1000)); hb busy; nogh show
chk "C3 gh fails, cache over 3 x TTL: check-failing alarm only" 'has "OLD PR check failing: gh error (cache 16 min old)" && ! has "PR 813"'
unset GH_JSON; export GH_JSON=$T/prs.json

# #1838: a PR whose card the router holds until a P0 ends: no alert
echo "== OLD PR held for P0 (#1838)"
rm -f "$REVIEW_DIR"/*.ok
printf '#!/bin/sh\necho bug\n' >"$T/lab-plain"
printf '#!/bin/sh\necho p0-of-9\n' >"$T/lab-sub"; chmod +x "$T"/lab-*
reset; hb busy; prs 813 claude4/1067-x 13; echo '{"card": 9}' >"$STATE_DIR/P0"
ALARM_CARD_LABELS_CMD="$T/lab-plain" run
chk "H1 13 h, card held by P0 9: no alert" '! has "OLD PR"'
reset; hb busy; prs 813 claude4/1067-x 13; ALARM_CARD_LABELS_CMD="$T/lab-plain" run
chk "H2 13 h, no P0: ESCALATE as before" 'has "OLD PR: #1067 PR 813 open 13 h (limit 4) reason no-ok ESCALATE"'
reset; hb busy; prs 813 claude4/1067-x 13; echo '{"card": 9}' >"$STATE_DIR/P0"
ALARM_CARD_LABELS_CMD="$T/lab-sub" run
chk "H3 card is a p0-of-9 sub-issue: alert" 'has "OLD PR: #1067 PR 813"'
reset; hb busy; prs 813 claude4/1067-x 13; echo '{"card": 1067}' >"$STATE_DIR/P0"
ALARM_CARD_LABELS_CMD="$T/lab-plain" run
chk "H4 card is the P0 card: alert" 'has "OLD PR: #1067 PR 813"'
reset; hb busy; prs 813 claude4/1067-x 13; echo '{"card": 9}' >"$STATE_DIR/P0"
ALARM_CARD_LABELS_CMD=false run
chk "H5 label lookup fails: alert (fail closed)" 'has "OLD PR: #1067 PR 813"'

finish
