#!/bin/sh
# #1833: the hook skips under a claude -p ancestor (a worker runs these tests); force "not headless".
export SESSION_HEADLESS=0
# Tests record-claude-status.py (#132): status file per instance.
# shellcheck disable=SC2015  # ok/bad always return 0
H=$(cd "$(dirname "$0")/.." && pwd)/record-claude-status.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR="$T" CLAUDE_STATUS_NAME=c1
# fake board: never touch the live board (#132 RCA)
BL=$T/board.log
# #417: ensure answers card 42 (FB_DOWN=1: board down) (#613: is-open = 0, unlogged)
# shellcheck disable=SC2016  # the fake expands its own args
printf '#!/bin/sh\n[ "$1" != is-open ] || exit 0\n[ -z "$FB_DOWN" ] || exit 1\necho "$*" >> "%s"\n[ "$1" != ensure ] || echo 42\n' "$BL" > "$T/fb"
chmod 700 "$T/fb"; export BOARD_CMD="$T/fb"
F=$T/status/c1.json
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }
hook() { printf '%s' "$1" | python3 -I "$H"; }
txt() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["text"])' "$F"; }

if out=$(hook '{"tool_name":"Bash","tool_input":{"command":"rm x","description":"Run the e2e test (#68)"}}'); then
  [ -z "$out" ] && ok || bad "output: $out"
else bad "exit"; fi
[ "$(txt)" = "Run the e2e test" ] && ok || bad "bash: $(txt)"
grep -q "rm x" "$F" && bad "command text leaked" || ok
[ "$(stat -c %a "$T/status")" = 700 ] && ok || bad "dir mode"

hook '{"tool_name":"Edit","tool_input":{"file_path":"/home/u/secret/app.py"}}'
[ "$(txt)" = "Editing app.py" ] && ok || bad "edit: $(txt)"
grep -q /home/u "$F" && bad "full path leaked" || ok

# small tools keep the previous line
hook '{"tool_name":"ToolSearch","tool_input":{"query":"x"}}'
[ "$(txt)" = "Editing app.py" ] && ok || bad "kept: $(txt)"

# Bash with no description: generic line, never a stale one
hook '{"tool_name":"Bash","tool_input":{"command":"cat x"}}'
[ "$(txt)" = "Running a command" ] && ok || bad "nodesc: $(txt)"

# #166: no issue numbers in the step line
hook '{"tool_name":"Bash","tool_input":{"description":"Fix #12 and #3 now"}}'
[ "$(txt)" = "Fix and now" ] && ok || bad "strip: $(txt)"
hook '{"tool_name":"Bash","tool_input":{"description":"#7"}}'
[ "$(txt)" = "Running a command" ] && ok || bad "only #N: $(txt)"
hook '{"tool_name":"Agent","tool_input":{"description":"Check #9"}}'
[ "$(txt)" = "Helper: Check" ] && ok || bad "agent: $(txt)"
hook '{"tool_name":"Bash","tool_input":{"description":"Use C# 2 ways"}}'
[ "$(txt)" = "Use C# 2 ways" ] && ok || bad "C#: $(txt)"

long=$(printf 'a%.0s' $(seq 1 200))
hook "{\"tool_name\":\"Bash\",\"tool_input\":{\"description\":\"$long\"}}"
[ "$(txt | wc -c)" = 81 ] && ok || bad "cut to 80"

hook 'not json' && ok || bad "bad json must exit 0"
chmod 500 "$T/status"
hook '{"tool_name":"Bash","tool_input":{"description":"x"}}' &&
  ok || bad "unwritable dir must exit 0"
chmod 700 "$T/status"

# task line (#132): tools/doing -> NAME.task, "#N" first
# #1631: "" clears for a worker; the manager gets the admin card (own test), so clear as claude2
TK=$T/status/c1.task
D=$(cd "$(dirname "$H")/../../.." && pwd)/tools/doing
"$D" "#138  Investigating   SSH" && ok || bad "doing exit"
python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));sys.exit(d["task"]!="#138 Investigating SSH")' "$TK" && ok || bad "task text"
[ "$(txt)" != "#138 Investigating SSH" ] && ok || bad "task wrote step file"
FB_DOWN=1 "$D" "no issue" 2>/dev/null && bad "board down: no #N accepted" || ok
"$D" 2>/dev/null && bad "no args accepted" || ok
[ -f "$TK" ] && ok || bad "bad call removed task"
CLAUDE_AGENT=claude2 "$D" "" && [ ! -f "$TK" ] && ok || bad "clear"
[ "$(cat "$BL")" = "$(printf 'promote 138\nsync-now\nsync-now')" ] && ok || bad "doing sync: $(cat "$BL")"
# #4022: doing promotes the task-line card before sync-now
# #417: no #N -> board ensure opens/reuses a card, line names it
: > "$BL"; "$D" "  Self-review   of hooks" && ok || bad "no #N refused"
[ "$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["task"])' "$TK")" = "#42 Self-review of hooks" ] && ok || bad "no #N: task not #42"
[ "$(cat "$BL")" = "$(printf 'ensure Self-review   of hooks\npromote 42\nsync-now')" ] && ok || bad "ensure then sync: $(cat "$BL")"
: > "$BL"; "$D" "  #43 x" && [ "$(cat "$BL")" = "$(printf 'promote 43\nsync-now')" ] && ok || bad "#N: ensure called"
CLAUDE_AGENT=claude2 "$D" "" && : > "$BL"
BOARD_CMD="" "$D" "#139 x" && ok || bad "empty board"
[ ! -s "$BL" ] && ok || bad "empty board called"
# shellcheck disable=SC2016  # the fake expands its own args
printf '#!/bin/sh\n[ "$1" != is-open ] || exit 0\nexit 1\n' > "$T/fb2"; chmod 700 "$T/fb2"
e=$(BOARD_CMD="$T/fb2" "$D" "#140 y" 2>&1) && ok || bad "focus fail exit"
case $e in *"sync-now failed"*) ok;; *) bad "no warn: $e";; esac

# hand-off (#132): --hand saves the task, --resume restores it
R=$T/status/c1.resume
rs() { python3 -I "$H" "$@"; }
tk() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["task"])' "$TK"; }
rs --task "#50 main work"
rs --hand "#7 reading your comment" && ok || bad "hand exit"
[ "$(tk)" = "#7 reading your comment" ] && ok || bad "hand task"
rs --hand "#8 second" && ok || bad "hand2"
[ "$(rs --resume)" = "#50 main work" ] && ok || bad "resume kept first"
[ "$(tk)" = "#50 main work" ] && ok || bad "resume task"
[ ! -f "$R" ] && ok || bad "resume file left"
[ -z "$(rs --resume)" ] && ok || bad "resume twice"
rs --hand "#9 h"; rs --task "#51 new"
[ ! -f "$R" ] && ok || bad "manual task kept resume"
[ -z "$(rs --resume)" ] && [ "$(tk)" = "#51 new" ] && ok || bad "stale resume"
rs --task ""; rs --hand "#9 h"
# #405: hand-off over no task -> resume clears the line
[ -z "$(rs --resume)" ] && ok || bad "empty resume printed"
[ ! -f "$TK" ] && ok || bad "hand-off line left (#405)"
[ ! -f "$R" ] && ok || bad "empty resume file left"
# #405: an old hand-off line is never saved as the task
rs --task "#370 reading your comment"; rs --hand "#319 reading your comment"
rs --resume >/dev/null; [ ! -f "$TK" ] && ok || bad "stuck hand-off restored"
"$D" "" && ok || bad "clear twice"

# #219: --now = numbers of fresh task lines, all status dirs
X=$T/x; mkdir -p "$X"; now=$(date +%s)
js() { printf '{"name":"%s","time":%s,"text":"t"}' "$1" "$2"; }
js c1 "$now" > "$T/status/c1.json"
printf '{"task":"#107 #205 reading"}' > "$T/status/c1.task"
js c2 "$now" > "$X/c2.json"; printf '{"task":"#219 Fix"}' > "$X/c2.task"
js c3 "$((now - 901))" > "$X/c3.json"
printf '{"task":"#5 old"}' > "$X/c3.task"
printf '{"task":"no number"}' > "$X/c4.task"; js c4 "$now" > "$X/c4.json"
nw() { CLAUDE_STATUS_DIRS="$X" python3 -I "$H" --now; }
# #395: only the first #N of a line -> one card per Claude
[ "$(nw | tr '\n' ,)" = "107 c1,219 c2," ] && ok || bad "now: $(nw | tr '\n' ,)"
printf '{"task":"#319 #337 #356 reading"}' > "$X/c2.task"
[ "$(nw | tr '\n' ,)" = "107 c1,319 c2," ] && ok || bad "now 3 nums: $(nw | tr '\n' ,)"
[ "$(nw | wc -l)" = 2 ] && ok || bad "now not 2 cards"
printf '{"task":"#7, #8 x"}' > "$X/c2.task"
[ "$(nw | tr '\n' ,)" = "107 c1,7 c2," ] && ok || bad "now comma: $(nw | tr '\n' ,)"
printf '{"task":"#219 Fix"}' > "$X/c2.task"
rm "$T/status/c1.task"
[ "$(nw | tr '\n' ,)" = "219 c2," ] && ok || bad "now no task: $(nw)"
[ -z "$(CLAUDE_STATUS_DIRS="" python3 -I "$H" --now)" ] && ok || bad "now one dir"

# #448: task in one dir, fresh step in another = ONE Claude
Y=$T/y; rm -rf "$X/c9.task"; mkdir -p "$Y"
js c9 "$((now - 2000))" > "$X/c9.json"; printf '{"time":%s,"task":"#294 Fix"}' "$now" > "$X/c9.task"
js c9 "$now" > "$Y/c9.json"
nw2() { CLAUDE_STATUS_DIRS="$X:$Y" python3 -I "$H" --now | tr '\n' ,; }
[ "$(nw2)" = "219 c2,294 c9," ] && ok || bad "now split dirs: $(nw2)"
js c9 "$((now - 2000))" > "$Y/c9.json"
[ "$(nw2)" = "219 c2," ] && ok || bad "now split stale: $(nw2)"

# #778: an ended route (STATE_DIR/ended/NAME.json) kills that
# worker's older task line for that card only
RA=$(cd "$(dirname "$H")/../../.." && pwd)/tools/route-act
mkdir -p "$T/ended"
printf '{"time":%s,"task":"#219 Fix"}' "$((now - 60))" > "$X/c2.task"
js c2 "$now" > "$X/c2.json"; rm -f "$X/c9.json" "$Y/c9.json"
[ "$(nw | tr '\n' ,)" = "219 c2," ] && ok || bad "778 before: $(nw | tr '\n' ,)"
printf '{"card":219,"time":%s}' "$now" > "$T/ended/c2.json"
[ "$(nw | tr '\n' ,)" = "" ] && ok || bad "778 ended hides: $(nw | tr '\n' ,)"
printf '{"card":5,"time":%s}' "$now" > "$T/ended/c2.json"
[ "$(nw | tr '\n' ,)" = "219 c2," ] && ok || bad "778 other card: $(nw | tr '\n' ,)"
printf '{"card":219,"time":%s}' "$((now - 120))" > "$T/ended/c2.json"
[ "$(nw | tr '\n' ,)" = "219 c2," ] && ok || bad "778 newer line wins: $(nw | tr '\n' ,)"
# route-act release writes the mark (the worker's file stays)
rm -f "$T/ended/c2.json"; : > "$BL"
"$RA" release 219 c2 && ok || bad "778 release rc"
[ "$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["card"])' "$T/ended/c2.json")" = 219 ] && ok || bad "778 mark card"
[ -f "$X/c2.task" ] && ok || bad "778 worker file touched"
[ "$(nw | tr '\n' ,)" = "" ] && ok || bad "778 after release: $(nw | tr '\n' ,)"
rm -rf "$T/ended"

# #712: stale lines at session start / stale resume
DUTY="#700 Reviewing worker PRs and replies"
ago() { python3 -c 'import sys,time;print(int(time.time())-int(sys.argv[1]))' "$1"; }
export CLAUDE_STATUS_NAME=claude
TKM=$T/status/claude.task RM=$T/status/claude.resume
printf '{"time":%s,"task":"#663 Old"}' "$(ago 9000)" > "$TKM"
printf '{"time":%s,"task":"#663 Old"}' "$(ago 9000)" > "$RM"
rs --session-start
[ "$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["task"])' "$TKM")" = "$DUTY" ] && [ ! -f "$RM" ] && ok || bad "712 stale start"
printf '{"time":%s,"task":"#12 Fresh"}' "$(ago 60)" > "$TKM"
rs --session-start
[ "$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["task"])' "$TKM")" = "#12 Fresh" ] && ok || bad "712 fresh kept"
rm -f "$TKM"; rs --session-start
[ -f "$TKM" ] && ok || bad "712 no line -> duty"
# a worker name is never touched
CLAUDE_STATUS_NAME=w9 rs --session-start
[ ! -f "$T/status/w9.task" ] && ok || bad "712 worker touched"
# resume: stale -> duty line, fresh -> kept
printf '{"time":%s,"task":"#663 Old"}' "$(ago 9000)" > "$RM"
[ "$(rs --resume)" = "$DUTY" ] && ok || bad "712 stale resume"
printf '{"time":%s,"task":"#12 Fresh"}' "$(ago 60)" > "$RM"
[ "$(rs --resume)" = "#12 Fresh" ] && ok || bad "712 fresh resume"
# the SessionStart hook wires it up (startup yes, compact no)
printf '{"time":%s,"task":"#663 Old"}' "$(ago 9000)" > "$TKM"
echo '{"source":"compact"}' | HOME=$T sh "$(dirname "$H")/show-session-facts.sh" >/dev/null 2>&1
grep -q '#663' "$TKM" && ok || bad "712 compact reset"
echo '{"source":"startup"}' | HOME=$T sh "$(dirname "$H")/show-session-facts.sh" >/dev/null 2>&1
grep -q '#700' "$TKM" && ok || bad "712 hook startup"
export CLAUDE_STATUS_NAME=c1

echo "test_record_claude_status: passed $pass, failed $fail"
[ "$fail" = 0 ]
