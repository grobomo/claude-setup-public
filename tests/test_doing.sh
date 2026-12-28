#!/usr/bin/env bash
# Tests for tools/doing (#487): options never make a card.
# Usage: bash tests/test_doing.sh
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/state CLAUDE_STATUS_NAME=tester
export CLAUDE_AGENT=claude  # #818: the manager unless a test says
export CALLS=$T/calls
printf '#!/bin/sh\necho "$*" >> "$CALLS"\n[ "$1" = ensure ] && echo 77\n[ "$1" = is-open ] && [ "$2" = 404 ] && exit 1\n[ "$1" = is-open ] && [ "$2" = 503 ] && exit 3\n[ "$1 $2 $3" = "is-open 818 --manager" ] && echo worker-ok && exit 4\n[ "$1 $2 $3" = "is-open 1042 --manager" ] && echo "routed to claude4" && exit 4\n[ "$1 $2 $3" = "is-open 703 --manager" ] && echo blocked && exit 4\nexit 0\n' > "$T/board"
chmod +x "$T/board"
export BOARD_CMD=$T/board
# #1379: fake gh (never the real one); GHOUT is its output, GHRC its rc
mkdir "$T/bin"
printf '#!/bin/sh\n[ "${GHRC:-0}" = 0 ] || exit "$GHRC"\nprintf "%%s" "${GHOUT-}"\n' > "$T/bin/gh"
chmod +x "$T/bin/gh"
export PATH=$T/bin:$PATH
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
run() { : > "$CALLS"; rm -rf "$STATE_DIR"; out=$("$ROOT/tools/doing" "$@" 2>&1); rc=$?; }
nocall() { [ ! -s "$CALLS" ] && [ ! -e "$STATE_DIR" ]; }

run --help
check "1 --help exits 0 with usage, no side effects" '[ $rc -eq 0 ] && [[ "$out" == *"tools/doing \"#138"* ]] && [[ "$out" != *case* ]] && nocall'
run -h
check "2 -h same" '[ $rc -eq 0 ] && [[ "$out" == *"Set my task line"* ]] && nocall'
run -x
check "3 -x exits 2, no side effects" '[ $rc -eq 2 ] && [[ "$out" == *"unknown option"* ]] && nocall'
run "--help me"
check "4 option-like first arg with text is refused" '[ $rc -eq 2 ] && nocall'
run "#5 work"
check "5 numbered line works, syncs board" '[ $rc -eq 0 ] && [ "$(printf "%s," $(cat "$CALLS"))" = "is-open,5,--manager,sync-now," ] && grep -rq "#5 work" "$STATE_DIR"'
run "Self-review"
check "6 no number still goes to ensure (#417)" '[ $rc -eq 0 ] && grep -q "^ensure Self-review" "$CALLS"'
run "P0 #450: gsu ask waits"
check "8 #568 one #N mid-line: that card, no ensure" '[ $rc -eq 0 ] && [ "$(tail -1 "$CALLS")" = "sync-now" ] && ! grep -q ensure "$CALLS" && grep -rq "#450 P0 #450: gsu ask waits" "$STATE_DIR"'
run "Fix #12 again (#12)"
check "9 #568 same #N twice counts as one" '[ "$(tail -1 "$CALLS")" = "sync-now" ] && ! grep -q ensure "$CALLS" && grep -rq "#12 Fix #12" "$STATE_DIR"'
run "Compare #3 and #4"
check "10 #568 two different numbers: ensure as before" '[ $rc -eq 0 ] && grep -q "^ensure Compare #3 and #4" "$CALLS" && grep -rq "#77 Compare" "$STATE_DIR"'
BOARD_CMD='' run "P0 #450: no board"
check "11 #568 no board: number still used" '[ $rc -eq 0 ] && grep -rq "#450 P0 #450: no board" "$STATE_DIR"'
run "#404 made-up card"
check "12 #613 number not an open issue: refused, no status" '[ $rc -eq 1 ] && [[ "$out" == *"not an open card"* ]] && [ ! -e "$STATE_DIR" ] && ! grep -q sync-now "$CALLS"'
run "P0 #404: mid-line too"
check "13 #613 mid-line number checked too" '[ $rc -eq 1 ] && [ ! -e "$STATE_DIR" ]'
run "#503 gh down"
check "14 #613 gh failed: warn, line still set" '[ $rc -eq 0 ] && [[ "$out" == *"could not check"* ]] && grep -rq "#503 gh down" "$STATE_DIR"'
run "Self-review"
check "15 #613 ensure card is checked too" '[ $rc -eq 0 ] && grep -q "^is-open 77" "$CALLS"'
# #818: a worker's card is never the manager's task line
run "#818 Writing worker spec"
check "16 #818 worker card (is-open 4): refused, no status, no sync" '[ $rc -eq 1 ] && [[ "$out" == *"#818 is queued for workers (worker-ok); use --take"* ]] && [ ! -e "$STATE_DIR" ] && ! grep -q sync-now "$CALLS"'
run --take "#818 Taking it myself"
check "17 #818 --take: no --manager check, line set" '[ $rc -eq 0 ] && grep -qx "is-open 818" "$CALLS" && grep -rq "#818 Taking it" "$STATE_DIR"'
CLAUDE_AGENT=claude3 run "#818 Worker on its own card"
check "18 #818 a worker (claude3) may name its card" '[ $rc -eq 0 ] && grep -qx "is-open 818" "$CALLS" && grep -rq "#818 Worker on" "$STATE_DIR"'
run "#503 gh down"
check "19 #818 gh failed: manager check also warns, goes on" '[ $rc -eq 0 ] && grep -qx "is-open 503 --manager" "$CALLS" && [[ "$out" == *"could not check"* ]]'
# #818 addendum (#703): a blocked card that is not the manager's
run "#703 Looking at it"
check "20 #818 blocked card (is-open 4 blocked): refused with blocked text" '[ $rc -eq 1 ] && [[ "$out" == *"#703 is blocked; use --take"* ]] && [[ "$out" != *worker-ok* ]] && [ ! -e "$STATE_DIR" ] && ! grep -q sync-now "$CALLS"'
run --take "#703 Unblocking it"
check "21 #818 blocked card --take: line set" '[ $rc -eq 0 ] && grep -qx "is-open 703" "$CALLS" && grep -rq "#703 Unblocking" "$STATE_DIR"'
run "#1042 held card"
check "22 #1046 routed card: refused, no line" '[ $rc -eq 1 ] && [[ "$out" == *"routed to claude4"* ]] && ! grep -rq "#1042" "$STATE_DIR" 2>/dev/null'
GHOUT=$(printf '1114 #1277 Fix x\n1200 #12777 other\n1300 Y (part of #1277)\n') run "#1277 x"
check "23 #1379 open PRs named: warning lists them, rc 0" '[ $rc -eq 0 ] && [[ "$out" == *"#1277 already has open PR(s): 1114 1300"* ]] && [[ "$out" != *1200* ]] && grep -rq "#1277 x" "$STATE_DIR"'
GHOUT='' run "#1277 x"
check "24 #1379 no PR: no warning" '! [[ "$out" == *"open PR"* ]] && [ $rc -eq 0 ]'
GHRC=1 GHOUT='1114 #1277 x' run "#1277 x"
check "25 #1379 gh fails: silent, line set" '[ $rc -eq 0 ] && [[ "$out" != *"open PR"* ]] && grep -rq "#1277 x" "$STATE_DIR"'
# #1633: a gh block must not hold doing: deferred message, line written, fast
mkdir -p "$T/gl"
printf '#!/bin/sh\ncase $1 in is-open) exit 0;; esac\nexec python3 -I -c "import sys,os; sys.path.insert(0,\\"%s/tools\\"); import gh_limit as g; r=g.run([\\"gh\\",\\"api\\",\\"x\\"]); sys.exit(r.returncode)"\n' "$ROOT" > "$T/board-gl"
chmod +x "$T/board-gl"
echo $(( $(date +%s) + 60 )) > "$T/gl/blocked-until"
t0=$SECONDS
BOARD_CMD=$T/board-gl GH_LIMIT_DIR=$T/gl GH_LIMIT_MAX_SLEEP=120 run "#1633 blocked"
check "26 #1633 gh block on: returns < 5 s, deferred message, rc 0, line set" '[ $((SECONDS-t0)) -lt 5 ] && [ $rc -eq 0 ] && [[ "$out" == *"sync deferred (rate limit)"* ]] && grep -rq "#1633 blocked" "$STATE_DIR"'
rm -f "$T/gl/blocked-until"
printf '#!/bin/sh\ncase $1 in is-open) exit 0;; esac\nsleep 30\n' > "$T/board-slow"
chmod +x "$T/board-slow"
t0=$SECONDS
BOARD_CMD=$T/board-slow DOING_SYNC_TIMEOUT=1 run "#1633 slow"
check "27 #1633 sync-now over the cap: killed, deferred message, rc 0" '[ $((SECONDS-t0)) -lt 8 ] && [ $rc -eq 0 ] && [[ "$out" == *"sync deferred"* ]] && grep -rq "#1633 slow" "$STATE_DIR"'
# #2276: hub journal note (fake hub on a unix socket; it logs requests)
cat > "$T/fakehub.py" <<'PY'
import http.server, json, os, socketserver, sys
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        o = {"tasks": [{"id": "T9", "payload": {"key": "board-card-12"}}]}
        self.out(o)
    def do_POST(self):
        b = self.rfile.read(int(self.headers["Content-Length"]))
        open(sys.argv[2], "a").write(b.decode() + "\n")
        self.out({})
    def out(self, o):
        d = json.dumps(o).encode()
        self.send_response(201); self.send_header("Content-Length", str(len(d)))
        self.end_headers(); self.wfile.write(d)
class S(socketserver.UnixStreamServer):
    def get_request(self):
        r = super().get_request(); return r[0], ("hub", 0)
S(sys.argv[1], H).serve_forever()
PY
export HUB_AGENT_TOKEN=ab12 HJ=$T/hubj
python3 -I "$T/fakehub.py" "$T/h.sock" "$HJ" & HP=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -S "$T/h.sock" ] && break; sleep 0.5; done
: > "$HJ"; HUB_SOCKET=$T/h.sock run "#12 Fixing X"
check "28 #2276 hub set: one note on the board-card task" '[ $rc -eq 0 ] && [ "$(wc -l < "$HJ")" = 1 ] && grep -q "\"task\": \"T9\"" "$HJ" && grep -q "\"type\": \"note\"" "$HJ" && grep -q "#12 Fixing X" "$HJ"'
: > "$HJ"; CLAUDE_AGENT=claude3 HUB_SOCKET=$T/h.sock run ""
check "29 #2276 empty line: no note" '[ $rc -eq 0 ] && [ ! -s "$HJ" ]'
: > "$HJ"; HUB_SOCKET=$T/h.sock run "#13 No task"
check "30 #2276 no hub task for the card: skipped quietly" '[ $rc -eq 0 ] && [ ! -s "$HJ" ] && [[ "$out" != *hub* ]]'
: > "$HJ"; HUB_SOCKET="" run "#12 Fixing X"
check "31 #2276 HUB_SOCKET unset: no note" '[ $rc -eq 0 ] && [ ! -s "$HJ" ]'
HUB_SOCKET=$T/dead.sock run "#12 Fixing X"
check "32 #2276 dead socket: rc 0, line written, one warning" '[ $rc -eq 0 ] && grep -rq "#12 Fixing X" "$STATE_DIR" && [ "$(printf "%s\n" "$out" | grep -c "hub note skipped")" = 1 ]'
kill $HP 2>/dev/null
run ""
check "7 empty clears" '[ $rc -eq 0 ]'
# #1631: the manager with no card works on today's admin card
TODAY=$(date +%F)
waitlog() { for _ in $(seq 50); do grep -q "$1" "$CALLS" && return 0; sleep 0.1; done; return 1; }
run ""
waitlog admin-log
check "33 #1631 empty line (manager): ensure today's admin card, line = that card" '[ $rc -eq 0 ] && grep -qx "ensure Manager admin $TODAY" "$CALLS" && grep -rq "#77 Manager admin $TODAY" "$STATE_DIR" && grep -q sync-now "$CALLS"'
check "34 #1631 ... and one admin-log line (no text placeholder)" 'grep -qx "admin-log 77 (no text)" "$CALLS"'
run "admin restart session"
waitlog admin-log
check "35 #1631 admin TEXT: same card, TEXT logged" '[ $rc -eq 0 ] && grep -qx "ensure Manager admin $TODAY" "$CALLS" && grep -qx "admin-log 77 restart session" "$CALLS" && grep -rq "#77 Manager admin" "$STATE_DIR"'
CLAUDE_AGENT=claude3 run ""
check "36 #1631 a worker still clears: no ensure, no admin-log" '[ $rc -eq 0 ] && ! grep -q "ensure\|admin-log" "$CALLS"'
run "administer the thing"
check "37 #1631 first word must be exactly admin" '[ $rc -eq 0 ] && grep -q "^ensure administer" "$CALLS" && ! grep -q admin-log "$CALLS"'
printf '#!/bin/sh\n[ "$1" = ensure ] && exit 1\nexit 0\n' > "$T/board2"; chmod +x "$T/board2"
BOARD_CMD=$T/board2 run ""
check "38 #1631 ensure fails: falls back to clearing, rc 0" '[ $rc -eq 0 ]'
printf '#!/bin/sh\n[ "$1" = admin-log ] && sleep 60\n[ "$1" = ensure ] && echo 77\nexit 0\n' > "$T/board3"; chmod +x "$T/board3"
t0=$(date +%s); BOARD_CMD=$T/board3 run ""
check "39 #1631 a hanging admin-log never blocks doing" '[ $rc -eq 0 ] && [ $(( $(date +%s) - t0 )) -lt 15 ]'
# #1631 step 4: day end. A fake date gives day 1, then day 2: the second day's
# first call asks the board to roll over (the mover closes day 1), once.
mkdir "$T/d2"; printf '#!/bin/sh\n[ "$1" = +%%F ] && echo "$DAYX" && exit 0\nexec /usr/bin/date "$@"\n' > "$T/d2/date"; chmod +x "$T/d2/date"
waitroll() { for _ in $(seq 50); do grep -q "$1" "$CALLS" && return 0; sleep 0.1; done; return 1; }
: > "$CALLS"; rm -rf "$STATE_DIR"
PATH=$T/d2:$PATH DAYX=2031-01-01 "$ROOT/tools/doing" "" >/dev/null 2>&1; waitroll admin-rollover
check "40 #1631 day 1: ensure + rollover of TODAY's title" 'grep -qx "ensure Manager admin 2031-01-01" "$CALLS" && grep -qx "admin-rollover Manager admin 2031-01-01" "$CALLS"'
: > "$CALLS"
PATH=$T/d2:$PATH DAYX=2031-01-01 "$ROOT/tools/doing" "admin again" >/dev/null 2>&1; waitlog admin-log; sleep 0.3
check "41 #1631 same day again: no second rollover" '! grep -q admin-rollover "$CALLS"'
: > "$CALLS"
PATH=$T/d2:$PATH DAYX=2031-01-02 "$ROOT/tools/doing" "" >/dev/null 2>&1; waitroll admin-rollover
check "42 #1631 day 2: new card (ensure of the new title) and rollover names it" 'grep -qx "ensure Manager admin 2031-01-02" "$CALLS" && grep -qx "admin-rollover Manager admin 2031-01-02" "$CALLS"'
echo "$pass passed, $fail failed"
[ $fail -eq 0 ]
