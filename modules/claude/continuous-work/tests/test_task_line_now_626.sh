#!/bin/bash
# Tests #626: the manager's task line always names a Now card.
# R1 writer -> tools/doing + snapshot check; R2 gate denies an
# off-Now card; R3 writer resyncs Now after idle; R4 board move/
# verify of my own card clears my line. Fakes only (board, claude).
# shellcheck disable=SC2016,SC2015  # ok/bad always return 0
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
R=$(cd "$D/../../.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/st CLAUDE_STATUS_NAME=mgr TASK_LINE_HEADLESS=0
export CLAUDE_AGENT=claude  # #818: the timer is the manager's
export BOARD_SNAPSHOT=$T/snap BOARD_CMD=$T/fb
export CLAUDE_PROJECTS=$T/proj PROJECT_DIR=/x/claude-setup
P=$T/proj/-x-claude-setup; mkdir -p "$P" "$T/st/status"
pass=0 fail=0
ok() { pass=$((pass + 1)); echo "ok   $*"; }
bad() { fail=$((fail + 1)); echo "FAIL $*"; }
# fake board: logs args; is-open exits $T/open (default 0)
cat > "$T/fb" <<FB
#!/bin/sh
echo "\$*" >> "$T/bcalls"
[ "\$1 \$2" = "is-open 700" ] && exit 0
[ "\$*" = "is-open 817 --manager" ] && exit 4
[ "\$1" = is-open ] && exit "\$(cat "$T/open" 2>/dev/null || echo 0)"
exit 0
FB
# fake claude: answers "$T/answer" as the model's line
cat > "$T/fc" <<FC
#!/bin/sh
printf '{"type":"result","result":"%s"}' "\$(cat "$T/answer")"
FC
chmod 700 "$T/fb" "$T/fc"; export CLAUDE_CMD=$T/fc
setline() { printf '{"time":1,"task":"%s"}' "$1" > "$T/st/status/mgr.task"; }
task() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["task"])' "$T/st/status/mgr.task" 2>/dev/null; }
snap() { printf '%s\n' "$@" > "$T/snap"; }
step() { echo "{\"type\":\"assistant\",\"message\":{\"content\":[{\"type\":\"text\",\"text\":\"work $1\"}]}}" >> "$P/s.jsonl"; }
writer() { echo "$1" > "$T/answer"; step "$1"; : > "$T/bcalls"
  out=$(python3 -I "$D/write-task-line-from-transcript.py"); }
gate() { # tool -> exit code of the gate
  printf '{"tool_name":"%s","tool_input":%s}' "$1" "$2" \
    | python3 -I "$D/require-task-line.py" 2>"$T/err"; echo $?; }

echo "== R1 writer: only a Now/Queued, open card"
setline "#77 Old work"; snap "#77 [Now] a" "#88 [Queued] b" "#89 [Waiting on user] c"
writer "#394 Checking the PR"   # not listed: a PR / Verify card
[ "$(task)" = "#77 Old work" ] && ! grep -q sync-now "$T/bcalls" && ok "R1 not listed kept: $out" || bad "R1a $(task) $out"
writer "#89 Asking the user"
[ "$(task)" = "#77 Old work" ] && ok "R1 Waiting kept: $out" || bad "R1b $(task) $out"
echo 1 > "$T/open"; writer "#88 Closed one"
[ "$(task)" = "#77 Old work" ] && case $out in *refused*) true ;; *) false ;; esac && ok "R1 closed refused: $out" || bad "R1c $(task) $out"
echo 0 > "$T/open"; writer "#88 Picking the next card"
[ "$(task)" = "#88 Picking the next card" ] && grep -qx "is-open 88 --manager" "$T/bcalls" && grep -qx "sync-now" "$T/bcalls" && ok "R1 Queued via tools/doing" || bad "R1d $(task) $out $(cat "$T/bcalls")"
# #818: a fresh worker-ok card (board is-open --manager: 4) stays
# off the manager's line; the journal line says why
setline "#77 Old work"; snap "#77 [Now] a" "#817 [Queued] spec {worker-ok}"
writer "#817 Writing worker spec"
[ "$(task)" = "#77 Old work" ] && ! grep -q sync-now "$T/bcalls" && case $out in *"#817 is queued for workers (worker-ok)"*kept) true ;; *) false ;; esac && ok "R1 worker-ok kept: $out" || bad "R1g $(task) $out"
setline "#77 Old work"; touch -d '30 minutes ago' "$T/snap"; writer "#394 Stale board"
[ "$(task)" = "#394 Stale board" ] && ok "R1 stale snapshot: tools/doing decides" || bad "R1e $(task) $out"

echo "== R2 gate: task card must be in Now"
setline "#5 x"
snap "#5 [Now] t"; [ "$(gate Edit '{}')" = 0 ] && ok "R2 Now allowed" || bad "R2a"
snap "#5 [Queued] t"; [ "$(gate Edit '{}')" = 0 ] && ok "R2 Queued allowed" || bad "R2b"
snap "#5 [Waiting on user] t"; [ "$(gate Edit '{}')" = 2 ] && grep -q "#626" "$T/err" && ok "R2 Waiting denied: $(cat "$T/err")" || bad "R2c"
snap "#50 [Now] t"; [ "$(gate Write '{}')" = 2 ] && grep -q "Verify, Parked" "$T/err" && ok "R2 not listed (#50 is not #5) denied" || bad "R2d"
[ "$(gate Bash '{"command":"tools/doing \"#50 y\""}')" = 0 ] && ok "R2 tools/doing still runs" || bad "R2e"
[ "$(gate Bash '{"command":"ls"}')" = 2 ] && ok "R2 other Bash denied" || bad "R2f"
touch -d '30 minutes ago' "$T/snap"; [ "$(gate Edit '{}')" = 0 ] && ok "R2 stale snapshot: fail open" || bad "R2g"
rm "$T/snap"; [ "$(gate Edit '{}')" = 0 ] && ok "R2 no snapshot: fail open" || bad "R2h"
snap "#50 [Now] t"; setline "#5 reading your comment"
[ "$(gate Edit '{}')" = 0 ] && ok "R2 hand-off exempt" || bad "R2i"

echo "== R3 writer: card fell to Queued while idle -> sync-now"
setline "#77 Old work"; snap "#77 [Queued] a"; writer "#77 Same card"
grep -qx "sync-now" "$T/bcalls" && case $out in *resynced*) true ;; *) false ;; esac && ok "R3 resynced: $out" || bad "R3a $out"
snap "#77 [Now] a"; writer "#77 Same card again"
grep -q "sync-now" "$T/bcalls" && bad "R3b synced a Now card" || ok "R3 Now card: no sync"
BOARD_CMD= ; export BOARD_CMD; snap "#77 [Queued] a"; writer "#77 No board"
[ ! -s "$T/bcalls" ] && ok "R3 BOARD_CMD empty: no board" || bad "R3c"
export BOARD_CMD=$T/fb

echo "== R4 board move/verify of my own card clears my line"
cat > "$T/gh" <<'GH'
#!/usr/bin/env python3
import json, sys
a = sys.argv[1:]
q = a[a.index("-f") + 1] if a[:2] == ["api", "graphql"] else ""
if "options" in q or 'field(name:"Status")' in q:
    print(json.dumps({"data": {"repositoryOwner": {"projectV2": {"id": "P", "field": {"id": "F", "options": [{"name": n, "id": n} for n in ("Now", "Queued", "Verify", "Done")]}}}}}))
elif "items(" in q:
    print(json.dumps({"data": {"repositoryOwner": {"projectV2": {"items": {"pageInfo": {"hasNextPage": False}, "nodes": [{"id": "I" + n, "content": {"number": int(n), "title": "t", "state": "OPEN"}, "fieldValueByName": {"name": "Now"}} for n in ("7", "8")]}}}}}))
GH
chmod 700 "$T/gh"
printf 'REPO=OWNER/REPO\nOWNER=OWNER\nPROJECT=1\n' > "$T/board.env"
bm() { GH=$T/gh BOARD_CONFIG=$T/board.env BOARD_QA=$T/qa BOARD_PRIOR=$T/prior SECRETARY_DB=$T/none.db \
  python3 -I "$R/tools/board" "$@" 2>&1; }
setline "#7 Shipping"; out=$(bm verify 7 --no-test "no visible change"); echo "     $out"
[ -z "$(task)" ] && case $out in *"task line cleared"*) true ;; *) false ;; esac && ok "R4 verify own card: line cleared" || bad "R4a task=$(task) $out"
setline "#7 Shipping"; out=$(bm move 8 Queued)
[ "$(task)" = "#7 Shipping" ] && ok "R4 move other card: line kept" || bad "R4b task=$(task) $out"
setline "#7 Shipping"; out=$(bm move 7 Queued)
[ -z "$(task)" ] && ok "R4 move own card: line cleared" || bad "R4c task=$(task) $out"

echo "== R5 another agent's card is not mine"
now=$(date +%s)
printf '{"name":"w5","time":%s}' "$now" > "$T/st/status/w5.json"
printf '{"time":%s,"task":"#665 Worker job"}' "$now" > "$T/st/status/w5.task"
printf '{"name":"mgr","time":%s}' "$now" > "$T/st/status/mgr.json"
snap "#665 [Now] a" "#77 [Now] b"
setline "#665 Taken"; [ "$(gate Edit '{}')" = 2 ] && grep -q "w5" "$T/err" && ok "R5 gate denies a card w5 holds: $(cat "$T/err")" || bad "R5a"
setline "#77 Mine"; [ "$(gate Edit '{}')" = 0 ] && ok "R5 own free card passes" || bad "R5b"
setline "#77 Old work"; writer "#665 Grabbing"
[ "$(task)" = "#77 Old work" ] && case $out in *"w5's card"*) true ;; *) false ;; esac && ok "R5 writer refuses: $out" || bad "R5c $(task) $out"
out=$("$R/tools/doing" "#665 Grabbing" 2>&1); rc=$?
[ "$rc" = 1 ] && [ "$(task)" = "#77 Old work" ] && ok "R5 doing refuses: $out" || bad "R5d rc=$rc $(task)"
out=$("$R/tools/doing" --take "#665 Grabbing" 2>&1)
[ "$(task)" = "#665 Grabbing" ] && ok "R5 doing --take works" || bad "R5e $(task) $out"
# the worker's own line still passes (its view: me = w5)
setline "#77 Mine"
printf '{"time":%s,"task":"#665 Worker job"}' "$now" > "$T/st/status/w5.task"
[ "$(CLAUDE_STATUS_NAME=w5 python3 -I "$D/record-claude-status.py" --owner 665)" = "" ] && ok "R5 own line is not foreign" || bad "R5f"
printf '{"name":"w5","time":%s}' "$((now - 1800))" > "$T/st/status/w5.json"
[ "$(python3 -I "$D/record-claude-status.py" --owner 665)" = "" ] && ok "R5 stale holder ignored" || bad "R5g"

echo "== R6 (#712) writer: a PR under review -> #700 duty line"
echo 1 > "$T/open"; snap "#77 [Now] a"; setline "#77 Old work"
writer "#487 Reviewing the PR"
[ "$(task)" = "#700 Reviewing worker PRs and replies" ] && ok "R6 PR -> duty line: $out" || bad "R6a $(task) $out"
writer "#481 Reviewing another PR"
[ "$(task)" = "#700 Reviewing worker PRs and replies" ] && case $out in *"kept duty"*) true ;; *) false ;; esac && ok "R6 duty kept: $out" || bad "R6b $(task) $out"
setline "#77 Old work"; snap "#77 [Now] a" "#89 [Waiting on user] c"
writer "#89 Asking the user"
[ "$(task)" = "#77 Old work" ] && ok "R6 listed card not mapped" || bad "R6c $(task) $out"
echo 0 > "$T/open"

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
