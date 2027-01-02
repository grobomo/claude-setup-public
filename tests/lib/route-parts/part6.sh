# shellcheck shell=bash
# shellcheck disable=SC2154  # vars set by the sourcing test
# Section 6 of test_route_cards_to_workers.sh (#1048).
# #1243 (plan label-processes item 5): Single holds, First goes
# ahead (2 h cap), DEPLOY_WORKER unchanged. Fake process files.
PR_=$T/proc-root; mkdir -p "$PR_/wiki/processes"
proc() { printf '# Process: %s\nVersion: 1\nUse when: x\nSingle: %s\nFirst: %s\n## Steps\n1. Do.\n## Helpers\n## Limits\n## Evidence\n## Done when\n- done\n' "$1" "$2" "$3" >"$PR_/wiki/processes/$1.md"; }
proc deploy yes yes; proc qa no yes
export PROCESS_ROOT=$PR_
DL='"worker-ok","deploy"'
reset; rm -f "$STATE_DIR/queued-seen.json"
cards "$(card 5 Queued 3 "$W")" "$(card 8 Queued 3 "$DL")" "$(card 9 Now 3 "$DL")"; r
chk "SF1 Single: deploy card held while one is in Now" '[[ $OUT == *"#8 held: process deploy is Single"* && $LOG == *"start claude2 5"* && $LOG != *"start claude2 8"* ]]'
reset; rm -f "$STATE_DIR/queued-seen.json"
cards "$(card 5 Queued 1 "$W")" "$(card 8 Queued 3 "$DL")"; r
chk "SF2 First: deploy card offered before a fresh P1 card" '[[ $LOG == *"start claude2 8"* && $LOG != *"start claude2 5"* ]]'
reset; echo '{"5": 1}' >"$STATE_DIR/queued-seen.json"
cards "$(card 5 Queued 1 "$W")" "$(card 8 Queued 3 "$DL")"; r
chk "SF3 2 h cap: an ordinary card waiting 2 h+ goes first" '[[ $LOG == *"start claude2 5"* && $LOG != *"start claude2 8"* ]]'
reset; rm -f "$STATE_DIR/queued-seen.json"
cards "$(card 8 Queued 3 "$DL")" "$(card 11 Queued 3 "$DL")"; ROUTE_WORKERS="claude2 claude3" r
chk "SF4 race: two idle workers, one tick -> one deploy card" '[[ $LOG == *"start claude2 8"* && $LOG != *"start claude3 11"* && $OUT == *"#11 held"* ]]'
reset; rm -f "$STATE_DIR/queued-seen.json"
cards "$(card 5 Queued 1 "$W")" "$(card 8 Queued 3 "$DL")"; DEPLOY_WORKER=claude3 r
chk "SF5 DEPLOY_WORKER set: other worker never gets deploy" '[[ $LOG == *"start claude2 5"* && $LOG != *"start claude2 8"* ]]'
unset PROCESS_ROOT
# #1114: the real default planner command (no stub) must run; CI
# runs this file, so the check rides here (workers cannot edit CI).
chk "PL9 default planner cmd runs (no ROUTE_PLANNER_CMD stub)" 'bash "$(dirname "$0")/test_route_planner_default_cmd.sh" >/dev/null 2>&1'
# #1355: ROUTE_PROPOSE_ADD_WORKER=off skips the propose-add-worker
# spawn (the speed-up); unset it still runs. Observed via its state file.
printf 'MemTotal: 64000000 kB\n' >"$T/mem"
printf 'pass\n' >"$T/okbin"  # run as python by the tool; board runs it too
printf '#!/bin/bash\nexit 0\n' >"$T/okboard"; chmod +x "$T/okboard"
python3 -I -c 'import json,sys,time
n=time.time()
for i in range(144):
    print(json.dumps({"kind":"admission-shadow","time":n-i*600,"held":"no-account"}))' >"$T/hist.jsonl"
reset; rm -f "$STATE_DIR/add-worker-proposed"; cards "$(card 5 Queued 3 "$W")"
(ROUTE_HISTORY=$T/hist.jsonl MEMINFO=$T/mem SECRETARY=$T/okbin BOARD=$T/okboard r)
chk "PK1 knob off: no propose-add-worker run" '[ ! -e "$STATE_DIR/add-worker-proposed" ]'
reset; cards "$(card 5 Queued 3 "$W")"
(ROUTE_HISTORY=$T/hist.jsonl MEMINFO=$T/mem SECRETARY=$T/okbin BOARD=$T/okboard ROUTE_PROPOSE_ADD_WORKER=on r)
chk "PK2 knob not off: propose-add-worker runs" '[ -e "$STATE_DIR/add-worker-proposed" ]'
rm -f "$STATE_DIR/add-worker-proposed"
# #1336: After: lines from unblock-cards keep a card out of this tick
reset; cards "$(card 5 Queued 3 "$W")"; echo "#5: blocked (After: PR 44 not done)" >"$T/unblock-out"; r
chk "AF1 '#N: blocked (After:...)' -> not routed" '[[ $LOG != *"start claude2 5"* ]] && [[ $OUT == *"#5 blocked"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; echo "#5: held (After: lookup failed: x)" >"$T/unblock-out"; r
chk "AF2 lookup error (held) -> not routed" '[[ $LOG != *"start claude2 5"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; echo "after: held all (bodies unreadable: x)" >"$T/unblock-out"; echo 1 >"$T/unblock-rc"; r
chk "AF3 held all + exit 1 -> still not routed" '[[ $LOG != *"start claude2 5"* ]]'
rm -f "$T/unblock-rc"; reset; cards "$(card 5 Queued 3 "$W")"; : >"$T/unblock-out"; r
chk "AF4 no After: line -> routed as before" '[[ $LOG == *"start claude2 5"* ]]'
rm -f "$T/unblock-out"

reset; cards "$(card 5 Queued 3 "$W")"
ROUTE_TIMING_MIN_S=0 r
chk "TM1 timing: tick line and cards cmd logged (#1350)" '[[ $OUT == *"timing: tick "* ]] && [[ $OUT == *"gets #5"* ]]'
reset; cards "$(card 5 Queued 3 "$W")"; r
chk "TM2 fast tick: no timing line, same routing" '[[ $OUT != *"timing:"* ]] && [[ $OUT == *"gets #5"* ]]'

# #1586: slow/failing cards-json -> cache (<=10 min) or one-line skip
cat >"$T/bin/cards-slow" <<'XEOF'
#!/bin/bash
sleep 5
XEOF
chmod +x "$T/bin/cards-slow"
rm -f "$STATE_DIR/cards-json-cache.json"
reset; cards "$(card 5 Queued 3 "$W")"; r
chk "CC1 good cards-json writes the cache" '[ -s "$STATE_DIR/cards-json-cache.json" ]'
reset; cards "$(card 5 Queued 3 "$W")"; r  # seeds the cache
SAVE=$ROUTE_CARDS_CMD; export ROUTE_CARDS_CMD=$T/bin/cards-slow
reset_keep() { rm -rf "$T/proc"/*; : >"$T/log"; rm -f "$T/routes.db"; }
# #4981: a stale list makes start re-check the card over REST: fake gh says open
printf '#!/bin/bash\necho %s\n' "'{\"state\":\"open\",\"labels\":[]}'" >"$T/bin/gh-open"
chmod +x "$T/bin/gh-open"; echo "REPO=OWNER/BOARD" >"$T/board-cc2.env"
reset_keep; ROUTE_GH_CMD=$T/bin/gh-open BOARD_CONFIG=$T/board-cc2.env ROUTE_CMD_TIMEOUT=1 r
chk "CC2 timeout + fresh cache: rc 0, stale cards, routed" '[ $RC = 0 ] && [[ $OUT == *"stale cards"* ]] && [[ $OUT != *Traceback* ]] && [[ $LOG == *"start claude2 5"* ]]'
# #4981 tick level: the board read fails with a rate limit, the cache is 40 min
# old. Card 6 (better priority) was closed since the cache, card 5 is open:
# the tick starts 5 and never 6 (real start path; only the worker run is faked).
printf '#!/bin/bash\necho "GraphQL: API rate limit already exceeded" >&2; exit 1\n' >"$T/bin/cards-limit"
cat >"$T/bin/gh-mixed" <<'GEOF'
#!/bin/bash
case "$2" in
*/issues/6) echo '{"state":"closed","labels":[{"name":"worker-ok"}]}';;
*) echo '{"state":"open","labels":[{"name":"worker-ok"}]}';;
esac
GEOF
chmod +x "$T/bin/cards-limit" "$T/bin/gh-mixed"
reset; cards "$(card 6 Queued 1 "$W")" "$(card 5 Queued 3 "$W")"; ROUTE_CARDS_CMD=$SAVE r  # seeds the cache
reset_keep; touch -d "-40 min" "$STATE_DIR/cards-json-cache.json"
ROUTE_CARDS_CMD=$T/bin/cards-limit ROUTE_GH_CMD=$T/bin/gh-mixed BOARD_CONFIG=$T/board-cc2.env r
chk "CC2b rate limit + 40 min cache: open card 5 started, closed card 6 not" '[ $RC = 0 ] && [[ $OUT == *"stale cards"* ]] && [[ $OUT == *"#6: not started: closed since"* ]] && [[ $LOG == *"start claude2 5"* ]] && [[ $LOG != *"start claude2 6"* ]]'
reset_keep; touch -d "-11 min" "$STATE_DIR/cards-json-cache.json"; ROUTE_CMD_TIMEOUT=1 r
chk "CC3 timeout + old cache: one-line skip, rc 0" '[ $RC = 0 ] && [[ $OUT == *"tick skipped"* ]] && [[ $OUT != *Traceback* ]] && [ -z "$LOG" ]'
reset; ROUTE_CMD_TIMEOUT=1 r
chk "CC4 timeout + no cache: one-line skip, rc 0" '[ $RC = 0 ] && [[ $OUT == *"no cache"* ]] && [ "$(grep -c . <<<"$OUT")" = 1 ]'
export ROUTE_CARDS_CMD=$SAVE
