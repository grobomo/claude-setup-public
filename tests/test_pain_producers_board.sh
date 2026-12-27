#!/bin/bash
# Board-group pain producers (#2298): each output is accepted by its sensor.
# P=dir overrides the producers dir (mutations).
D=$(cd "$(dirname "$0")/.." && pwd)
P=${P:-"$D/modules/pain/producers"}
S="$D/modules/pain/sensors"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
OK=0; BAD=0
chk() { if eval "$2"; then echo "PASS  $1"; OK=$((OK+1)); else echo "FAIL  $1"; BAD=$((BAD+1)); fi; }
mkdir -p "$T/bin"
# Fakes on PATH: each prints $FAKE_<NAME> from the environment.
for n in deadline hubtasks boardjson blocks attach verdicts; do
  printf '#!/bin/bash\n[ -n "$FAKE_FAIL" ] && exit 3\nf=FAKE_%s\nprintf "%%s\\n" "${!f}"\n' "$n" >"$T/bin/$n"
  chmod +x "$T/bin/$n"
done
unset PAIN_CMD  # sensors raise a real pain when set; we only read exit codes
export PATH="$T/bin:$PATH" PAIN_PRODUCER_TIMEOUT=5
# Producer P1 -> sensor S1 with env var V naming the file; echoes sensor exit.
sense() { "$P/$1" >"$T/out.json" 2>/dev/null || { echo prod; return; }
  env "$3=$T/out.json" python3 -I "$S/$2" >/dev/null; echo $?; }
OLD=$(date -d '2 days ago' '+%Y-%m-%d %H:%M'); NEW=$(date -d '2 days' '+%Y-%m-%d %H:%M')

# past-due
export DEADLINE_CMD="$T/bin/deadline"
export FAKE_deadline="1  $NEW  open  later  #5
2  $OLD  done  finished"
chk "past-due: future open, old done -> sensor 0" '[ "$(sense past-due past-due PAIN_DEADLINES_FILE)" = 0 ]'
export FAKE_deadline="3  $OLD  open  late"
chk "past-due: old open -> sensor 1" '[ "$(sense past-due past-due PAIN_DEADLINES_FILE)" = 1 ]'
export FAKE_deadline="garbage"
chk "past-due: bad list -> producer fails, no output" '[ "$(sense past-due past-due PAIN_DEADLINES_FILE)" = prod ] && [ ! -s "$T/out.json" ]'
FAKE_FAIL=1 chk "past-due: tool fails -> producer fails" '[ "$(sense past-due past-due PAIN_DEADLINES_FILE)" = prod ]'

# state-mismatch (split the one object like the step 6 writer)
split() { python3 -I -c '
import json,sys
d=json.load(open(sys.argv[1]))
json.dump(d["board"],open(sys.argv[2],"w")); json.dump(d["hub_tasks"],open(sys.argv[3],"w"))' "$T/out.json" "$T/b.json" "$T/h.json"; }
sm() { "$P/state-mismatch" >"$T/out.json" 2>/dev/null || { echo prod; return; }
  split; PAIN_BOARD_FILE="$T/b.json" PAIN_HUB_TASKS_FILE="$T/h.json" python3 -I "$S/state-mismatch" >/dev/null; echo $?; }
export PAIN_HUB_TASKS_CMD=hubtasks PAIN_BOARD_CMD=boardjson PAIN_STATUS_BLOCKS_CMD=blocks
export FAKE_hubtasks='{"tasks":[{"state":"claimed","payload":{"board_card":7}},{"state":"ready","payload":{"board_card":8}}]}'
export FAKE_boardjson='[{"number":7,"status":"Now","labels":[]},{"number":8,"status":"Queued","labels":["x"]}]'
export FAKE_blocks="7"
chk "state-mismatch: board matches hub -> sensor 0" '[ "$(sm)" = 0 ]'
export FAKE_blocks=""
chk "state-mismatch: Now card without block -> sensor 1" '[ "$(sm)" = 1 ]'
export FAKE_blocks=7 FAKE_boardjson='[{"number":7,"status":"Queued","labels":[]},{"number":8,"status":"Queued","labels":[]}]'
chk "state-mismatch: card 7 not in Now -> sensor 1" '[ "$(sm)" = 1 ]'
chk "state-mismatch: output has board and hub_tasks keys" 'python3 -I -c "import json;d=json.load(open(\"$T/out.json\"));assert set(d)=={\"board\",\"hub_tasks\"}"'
chk "state-mismatch: default tool missing -> exit 3" '[ "$(mkdir -p "$T/tr/modules/pain/producers" "$T/tr/tools"; cp "$P/state-mismatch" "$T/tr/modules/pain/producers/"; env -u PAIN_STATUS_BLOCKS_CMD "$T/tr/modules/pain/producers/state-mismatch" >/dev/null 2>&1; echo $?)" = 3 ]'
export FAKE_boardjson='not json'
chk "state-mismatch: bad board JSON -> producer fails" '[ "$(sm)" = prod ]'

# #3494: PAIN_BOARD_CACHE. The logging fake counts board calls.
printf '#!/bin/bash\necho x >> "%s/calls"\nprintf "%%s\\n" "$FAKE_boardjson"\n' "$T" >"$T/bin/boardlog"
chmod +x "$T/bin/boardlog"
export PAIN_BOARD_CMD=boardlog FAKE_boardjson='[{"number":9,"status":"Queued","labels":[]}]' FAKE_blocks=""
CF="$T/cards.json"
echo '[{"number":7,"status":"Now","labels":[]}]' >"$CF"; touch -d '30 seconds ago' "$CF"
rm -f "$T/calls"
c1=$(PAIN_BOARD_CACHE="$CF" "$P/state-mismatch" 2>/dev/null); export c1 c2 c3
chk "cache 30 s old: cached cards used, no board call" '[[ "$c1" = *\"card\":\ 7* ]] && [ ! -e "$T/calls" ]'
touch -d '200 seconds ago' "$CF"; rm -f "$T/calls"
c2=$(PAIN_BOARD_CACHE="$CF" "$P/state-mismatch" 2>/dev/null); export c1 c2 c3
chk "cache 200 s old: one board call" '[[ "$c2" = *\"card\":\ 9* ]] && [ "$(wc -l <"$T/calls")" = 1 ]'
rm -f "$T/calls"
c3=$(PAIN_BOARD_CACHE="$CF" PAIN_BOARD_CACHE_MAX_S=300 "$P/state-mismatch" 2>/dev/null); export c1 c2 c3
chk "PAIN_BOARD_CACHE_MAX_S=300 keeps 200 s cache" '[[ "$c3" = *\"card\":\ 7* ]] && [ ! -e "$T/calls" ]'
echo 'not json' >"$CF"; rm -f "$T/calls"
PAIN_BOARD_CACHE="$CF" "$P/state-mismatch" >/dev/null 2>&1
chk "cache bad JSON: one board call" '[ "$(wc -l <"$T/calls")" = 1 ]'
rm -f "$T/calls"; "$P/state-mismatch" >/dev/null 2>&1
chk "cache unset: one board call" '[ "$(wc -l <"$T/calls")" = 1 ]'
# #3562: board call fails or times out -> stale cache (PAIN_BOARD_STALE_MAX_S, 600)
printf '#!/bin/bash\nsleep 6\n' >"$T/bin/boardslow"; printf '#!/bin/bash\nexit 1\n' >"$T/bin/boardfail"
chmod +x "$T/bin/boardslow" "$T/bin/boardfail"
echo '[{"number":7,"status":"Now","labels":[]}]' >"$CF"
stale() { PAIN_BOARD_CMD=$1 PAIN_BOARD_TIMEOUT=2 PAIN_BOARD_CACHE="$CF" "${@:2}" "$P/state-mismatch" >"$T/so" 2>"$T/se"; echo $?; }
touch -d '300 seconds ago' "$CF"
chk "stale: timeout + 300 s cache -> exit 0, cards, age line" '[ "$(stale boardslow)" = 0 ] && grep -q "\"card\": 7" "$T/so" && [ "$(wc -l <"$T/se")" = 1 ] && grep -qE "30[0-9]s old" "$T/se"'
chk "stale: board exit 1 + 300 s cache -> exit 0, cards" '[ "$(stale boardfail)" = 0 ] && grep -q "\"card\": 7" "$T/so"'
chk "stale: STALE_MAX_S=100 refuses 300 s cache" '[ "$(PAIN_BOARD_STALE_MAX_S=100 stale boardslow)" = 1 ] && grep -q "timed out after" "$T/se" && [ ! -s "$T/so" ]'
touch -d '700 seconds ago' "$CF"
chk "stale: 700 s cache -> exit 1, timed out after" '[ "$(stale boardslow)" = 1 ] && grep -q "timed out after" "$T/se" && [ ! -s "$T/so" ]'
export PAIN_BOARD_CMD=boardjson

# unread-attachment
export PAIN_ATTACHMENTS_CMD=attach
NOW=$(date +%s)
export FAKE_attach="{\"messages\":[{\"id\":\"m1\",\"ts\":$((NOW-200000)),\"attachments\":[\"a.png\"]}],\"opened\":[{\"message\":\"m1\",\"attachment\":\"a.png\"}]}"
chk "unread-attachment: opened -> sensor 0" '[ "$(sense unread-attachment unread-attachment PAIN_ATTACHMENTS_FILE)" = 0 ]'
export FAKE_attach="{\"messages\":[{\"id\":\"m1\",\"ts\":$((NOW-200000)),\"attachments\":[\"a.png\"]}],\"opened\":[]}"
chk "unread-attachment: old unopened -> sensor 1" '[ "$(sense unread-attachment unread-attachment PAIN_ATTACHMENTS_FILE)" = 1 ]'
export FAKE_attach="{\"messages\":[{\"id\":\"m1\",\"ts\":$((NOW-60)),\"attachments\":[\"a.png\"]}],\"opened\":[]}"
chk "unread-attachment: young unopened (grace) -> sensor 0" '[ "$(sense unread-attachment unread-attachment PAIN_ATTACHMENTS_FILE)" = 0 ]'
export FAKE_attach='{"messages":"x"}'
chk "unread-attachment: bad shape -> producer fails" '[ "$(sense unread-attachment unread-attachment PAIN_ATTACHMENTS_FILE)" = prod ]'

# verdict-invalid
export PAIN_VERDICTS_CMD=verdicts
export FAKE_verdicts='{"verdicts":[{"pr":4,"changed":["a"],"looked":["a","b"],"text":"fine"}]}'
chk "verdict-invalid: sound -> sensor 0" '[ "$(sense verdict-invalid verdict-invalid PAIN_VERDICTS_FILE)" = 0 ]'
export FAKE_verdicts='{"verdicts":[{"pr":4,"changed":["a"],"looked":["b"],"text":"fine"}]}'
chk "verdict-invalid: blind -> sensor 1" '[ "$(sense verdict-invalid verdict-invalid PAIN_VERDICTS_FILE)" = 1 ]'
export FAKE_verdicts='{"verdicts":[{"pr":4}]}'
chk "verdict-invalid: missing keys -> producer fails" '[ "$(sense verdict-invalid verdict-invalid PAIN_VERDICTS_FILE)" = prod ]'

# read only: no file written in the producers dir or cwd
chk "producers write no file" '! grep -nE "\bopen\(|write_text|>>" "$P"/past-due "$P"/state-mismatch "$P"/unread-attachment "$P"/verdict-invalid'
echo "$OK passed, $BAD failed"; [ "$BAD" = 0 ]
