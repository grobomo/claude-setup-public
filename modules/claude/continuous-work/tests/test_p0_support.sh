#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034
# #4497: P0 support watch. SESSION FACTS, the Stop hook and the status line
# name the open delegate key for a P0 signal over its threshold, or "none".
# Usage: bash tests/test_p0_support.sh [P0_SUPPORT_SCRIPT]
export SESSION_HEADLESS=0
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
PS=${1:-$HERE/p0-support.py}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export HOME=$T STATE_DIR=$T/state PLANNER_STATE_DIR=$T/planner BOARD_CARDS_CACHE=$T/cards.json \
  PROJECT_DIR=$T/p BOARD_CMD='' SECRETARY_CMD='' SYSTEMCTL_CMD=true SNAPSHOT_LOG=$T/snap.log \
  PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' GROUP_STATUS_CMD='' P0_SUPPORT_CMD=$PS P0_BOARD_CMD=$T/board
mkdir -p "$STATE_DIR" "$PLANNER_STATE_DIR" "$PROJECT_DIR"
printf "#!/bin/sh\nexit 1\n" > "$T/board"; chmod +x "$T/board"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:-}"; fail=$((fail+1)); fi; }
facts() { out=$(sh "$HERE/show-session-facts.sh" </dev/null 2>&1 | grep -A1 'P0 support' || true); }
now=$(date +%s)
echo '{"items": []}' > "$BOARD_CARDS_CACHE"
printf '{"t": %s, "result": "ok"}\n' "$now" > "$PLANNER_STATE_DIR/planner-ticks.jsonl"

facts
check "1 calm: no P0 support line" '[ -z "$out" ]'

# #4571: a sanitized sample of measure-worker-busy --json --causes output:
# fleet 44% busy, top idle cause p0-standby/none-startable (router sub-cause)
SAMPLE=$HERE/tests/fleet-busy-cache.sample.json
cp "$SAMPLE" "$STATE_DIR/fleet-busy.cache"
out=$(python3 -I "$PS" --stop); rm -f "$STATE_DIR/manager-rules.log" "$STATE_DIR"/p0-support-break.*
check "2a sample cache (44%, p0-standby/none-startable): --stop says none for fleet-busy" '[[ "$out" == "none for fleet-busy"*"p0-standby/none-startable"* ]]'
# drift: every p0-standby sub-cause in the sample is still a name the writer makes
MWB=$HERE/../../../tools/measure-worker-busy
out=$(python3 -I - "$MWB" "$SAMPLE" <<'PY'
import importlib.machinery as M, importlib.util as U, json, sys
m = U.module_from_spec(U.spec_from_loader("mwb", M.SourceFileLoader("mwb", sys.argv[1])))
m.__spec__.loader.exec_module(m)
made = {m.tick_label("p0-standby", None, s) for s in ("in-review", "none-startable")}
names = {k for r in json.load(open(sys.argv[2])) for k in r["causes"] if k.startswith("p0-standby/")}
print(" ".join(sorted(names - made)) or "ok")
PY
)
check "2b drift: measure-worker-busy still writes the sample p0-standby sub-causes" '[ "$out" = ok ]'
echo '[{"worker":"claude1","busy":40,"causes":{"p0-standby/in-review":90,"busy":60}},{"worker":"claude2","busy":40,"causes":{"p0-standby":50}}]' > "$STATE_DIR/fleet-busy.cache"
facts
check "2 fleet low + p0-standby, no key: none + rule break" '[[ "$out" == *"none for fleet-busy"* ]] && [[ "$out" == *"Rule break"* ]]'
out=$(python3 -I "$PS" --stop); rc=$?
check "3 --stop prints the gap and logs one break" '[ $rc = 0 ] && [[ "$out" == "none for fleet-busy"* ]] && [ "$(grep -c rule:p0-support "$STATE_DIR/manager-rules.log")" = 1 ]'
python3 -I "$PS" --stop >/dev/null
check "4 second --stop in the hour: no second break" '[ "$(grep -c rule:p0-support "$STATE_DIR/manager-rules.log")" = 1 ]'
out=$(python3 -I "$PS" --key)
check "5 --key says none" '[ "$out" = none ]'

echo '[{"worker":"claude1","busy":40,"causes":{"quota":90}}]' > "$STATE_DIR/fleet-busy.cache"
facts
check "6 low busy but other top cause: calm" '[ -z "$out" ]'
echo '[{"worker":"claude1","busy":40,"causes":{"merge-backlog/p0-standby":90,"p0-standby/in-review":10}}]' > "$STATE_DIR/fleet-busy.cache"
facts
check "6b top cause merge-backlog/p0-standby (state part not idle): calm" '[ -z "$out" ]'
check "6c --facts logs one line per run with fleet %, top cause, signals" '[ "$(grep -c . "$STATE_DIR/p0-support.log")" -ge 3 ] && tail -1 "$STATE_DIR/p0-support.log" | grep -q "fleet=40% top=merge-backlog/p0-standby signals=none"'
echo '[{"worker":"claude1","busy":80,"causes":{"p0-standby":90}}]' > "$STATE_DIR/fleet-busy.cache"
facts
check "7 busy 80%: calm" '[ -z "$out" ]'

echo '[{"worker":"claude1","busy":40,"causes":{"none-startable":90}}]' > "$STATE_DIR/fleet-busy.cache"
DEL=$HERE/../../../tools/delegate
k=$(python3 "$DEL" --draft "p0-support:fleet-busy feed standby workers") || exit 1
facts
check "8 open key covers it: line names the key" '[[ "$out" == *"$k for fleet-busy"* ]] && [[ "$out" != *"none for"* ]]'
out=$(python3 -I "$PS" --stop)
check "9 covered: --stop prints nothing" '[ -z "$out" ]'
out=$(python3 -I "$PS" --key)
check "10 --key is the key" '[ "$out" = "$k" ]'

card() { echo "{\"items\": [{\"number\": 5, \"state\": \"$1\", \"title\": \"#5 $k job\", \"status\": \"$2\", \"updated\": \"$(date -u -d "@$((now-$3))" +%Y-%m-%dT%H:%M:%SZ)\"}]}" > "$BOARD_CARDS_CACHE"; }
card OPEN Queued 3600
out=$(python3 -I "$PS" --key)
check "11a fresh open card names the key: still covered (#4631)" '[ "$out" = "$k" ]'
card OPEN Queued $((30*3600))
out=$(python3 -I "$PS" --key)
check "11b card older than the 24 h cap: not covered" '[ "$out" = none ]'
out=$(P0_CARD_MAX_H=48 python3 -I "$PS" --key)
check "11c P0_CARD_MAX_H=48 lifts the cap: covered" '[ "$out" = "$k" ]'
card OPEN Done 3600
out=$(python3 -I "$PS" --key)
check "11d Done status: not covered" '[ "$out" = none ]'
card OPEN Verify 3600
out=$(python3 -I "$PS" --key)
check "11e Verify status: not covered" '[ "$out" = none ]'
card CLOSED Queued 3600
out=$(python3 -I "$PS" --key)
check "11f closed card: not covered" '[ "$out" = none ]'
echo "{\"items\": [{\"number\": 5, \"state\": \"OPEN\", \"title\": \"#5 $k job\", \"status\": \"Queued\"}]}" > "$BOARD_CARDS_CACHE"
out=$(python3 -I "$PS" --key)
check "11g card with no time: not covered" '[ "$out" = none ]'
echo '{"items": []}' > "$BOARD_CARDS_CACHE"
python3 "$DEL" --done "$k" >/dev/null
out=$(python3 -I "$PS" --key)
check "12 key marked done: none again" '[ "$out" = none ]'

# planner gap and approval age
echo '[]' > "$STATE_DIR/fleet-busy.cache"
printf '{"t": %s, "result": "ok"}\n' $((now-3600)) > "$PLANNER_STATE_DIR/planner-ticks.jsonl"
out=$(python3 -I "$PS" --facts)
check "13 planner tick 60 min old: none for planner-gap" '[[ "$out" == *"none for planner-gap"* ]]'
printf '{"t": %s}\n' "$now" > "$PLANNER_STATE_DIR/planner-ticks.jsonl"
old=$(date -u -d "@$((now-50000))" +%FT%TZ)
echo "{\"items\": [{\"number\": 7, \"state\": \"OPEN\", \"status\": \"Pending approval\", \"title\": \"x\", \"updated\": \"$old\"}]}" > "$BOARD_CARDS_CACHE"
out=$(python3 -I "$PS" --facts)
check "14 approval card 13 h old: none for approval-age" '[[ "$out" == *"none for approval-age"* ]]'
# #4613: age counts from the move into Pending approval; a stale cache is re-read
recent=$(date -u -d "@$((now-3600))" +%FT%TZ)
row="{\"number\": 7, \"state\": \"OPEN\", \"status\": \"Pending approval\", \"title\": \"x\", \"updated\": \"$old\", \"status_at\": \"$recent\"}"
echo "{\"items\": [$row]}" > "$BOARD_CARDS_CACHE"
out=$(python3 -I "$PS" --facts)
check "14b moved in 1 h ago, edited 13 h ago: no approval-age" '[[ "$out" != *"approval-age"* ]]'
echo "{\"items\": [{\"number\": 7, \"state\": \"OPEN\", \"status\": \"Pending approval\", \"title\": \"x\", \"updated\": \"$old\"}]}" > "$BOARD_CARDS_CACHE"
touch -d "@$((now-8*3600))" "$BOARD_CARDS_CACHE"
printf '#!/bin/sh\necho "$@" >> %s/board.calls\necho %s\n' "$T" "'[$row]'" > "$T/board"; chmod +x "$T/board"
out=$(python3 -I "$PS" --facts)
check "14c 8 h old cache: refreshed with board cards-json, fresh row not old" '[[ "$out" != *"approval-age"* ]] && grep -qx cards-json "$T/board.calls"'
rm -f "$T/board.calls"
out=$(python3 -I "$PS" --facts)
check "14c2 good read inside the gap: reused, no second board call" '[[ "$out" != *"approval-age"* ]] && [ ! -e "$T/board.calls" ]'
printf '#!/bin/sh\nexit 1\n' > "$T/board"
out=$(python3 -I "$PS" --facts)
check "14d stale cache, refresh fails: no alarm from stale data" '[[ "$out" != *"approval-age"* ]]'
echo 'garbage' > "$BOARD_CARDS_CACHE"; echo garbage > "$STATE_DIR/fleet-busy.cache"
out=$(python3 -I "$PS" --facts); rc=$?
check "15 bad input: no alarm, exit 0" '[ $rc = 0 ] && [ -z "$out" ]'

# Stop hook and status line
# fake non-headless "claude" parent: a worker runs this test under claude -p
printf '#!/bin/sh\npython3 -I "$1"\n' > "$T/claude"; chmod +x "$T/claude"
export SECRETARY_CMD=$T/sec STATUS_CMD=$T/sec; printf '#!/bin/sh\nexit 0\n' > "$T/sec"; chmod +x "$T/sec"
stop() { echo '{"session_id":"abcdefgh","last_assistant_message":"WAITING: x"}' | "$T/claude" "$HERE/keep-working-on-stop.py"; }
echo '[{"worker":"claude1","busy":10,"causes":{"p0-standby":90}}]' > "$STATE_DIR/fleet-busy.cache"
echo '{"items": []}' > "$BOARD_CARDS_CACHE"; : > "$STATE_DIR/delegate.jsonl"; rm -f "$STATE_DIR"/p0-support-break.*
out=$(stop)
check "16 Stop hook blocks: P0 SUPPORT MISSING" '[[ "$out" == *"P0 SUPPORT MISSING"* ]] && [[ "$out" == *"none for fleet-busy"* ]]'
out=$(echo '{"model":{"display_name":"M"}}' | python3 -I "$HERE/../usage/show-claude-statusline.py")
check "17 status line shows P0 none" '[[ "$out" == *"| P0 none" ]]'
k=$(python3 "$DEL" --draft "p0-support:fleet-busy again") || exit 1
out=$(stop)
check "18 covered: Stop hook does not block on P0 support" '[[ "$out" != *"P0 SUPPORT MISSING"* ]]'
out=$(echo '{"model":{"display_name":"M"}}' | python3 -I "$HERE/../usage/show-claude-statusline.py")
check "19 status line shows the key" '[[ "$out" == *"| P0 $k" ]]'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
