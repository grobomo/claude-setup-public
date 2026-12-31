#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# tools/worker-alarm ASSIGN-IDLE (#3521): a worker assigned to an open card
# with nothing to start for ALARM_ASSIGN_IDLE_MIN (10) min.
# S=path overrides the tool (mutations).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/worker-alarm"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export STATE_DIR=$T/state ROUTE_DB=$T/routes.db
export ROUTE_PROC=$T/proc WORKER_STATUS_DIR=$T/ws
export ROUTE_ENABLED=1 ROUTE_WORKERS="w5 w6"
export ALARM_ENV_FILE=$T/no-wake.env ALARM_PRS_CMD="echo []"
export ALARM_BUSY_CMD="echo" REVIEW_DIR=$T/rv ALARM_MERGED_CMD="echo []"
export ALARM_FREE_KEYS_CMD=true  # #4523: no real feed or git
export ROUTE_WORKER_TICKS=$T/ticks.jsonl ROUTE_HISTORY=$T/none
export PAIN_CMD=true MASTER_LOG_CMD=true
export ALARM_CARD_STATE_CMD="$T/cardstate"
NOW=1000000
printf '#!/bin/bash\ngrep -qx "$1" "$(dirname "$0")/open" && echo OPEN || echo CLOSED\n' >"$T/cardstate"
chmod +x "$T/cardstate"
reset() {
  rm -rf "$STATE_DIR" "$T/proc" "$T/ws" "$REVIEW_DIR" "$ROUTE_WORKER_TICKS"
  mkdir -p "$STATE_DIR" "$T/proc" "$T/ws" "$REVIEW_DIR"; echo 20 >"$T/open"
  printf '{"time": %s, "workers": {"w5": {"state": "busy"}, "w6": {"state": "assigned"}}}' \
    "$NOW" >"$STATE_DIR/router-heartbeat.json"
}
# ticks MIN: w6 assigned to #20 for MIN min (a tick per min, before that
# busy); w5 busy throughout.
ticks() {
  python3 - "$ROUTE_WORKER_TICKS" "$NOW" "$1" <<'PY'
import json, sys
p, now, m = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
with open(p, "a") as f:
    for t in range(now - m * 60 - 240, now + 1, 60):
        pin = t >= now - m * 60
        f.write(json.dumps({"t": t, "w": "w5", "state": "busy", "why": "", "queued_ok": 5}) + "\n")
        f.write(json.dumps({"t": t, "w": "w6", "state": "assigned" if pin else "busy",
                            "why": "assigned to #20" if pin else "", "queued_ok": 5}) + "\n")
PY
}
run() { OUT=$(ALARM_NOW=$NOW python3 "$S" 2>&1); RC=$?; }
has() { grep -qF -- "$1" <<<"$OUT"; }

reset; ticks 11; run
chk "I1 assigned 11 min to open #20: one line naming w6, #20, 11 min" '[ "$(grep -c ASSIGN-IDLE <<<"$OUT")" = 1 ] && has "ASSIGN-IDLE: w6 assigned to open card #20, nothing to start for 11 min"'
reset; ticks 9; run
chk "I2 assigned 9 min: no line" '! has ASSIGN-IDLE'
reset; ticks 11; : >"$T/open"; run
chk "I3 card 20 closed: no line" '! has ASSIGN-IDLE'
reset; ticks 11
python3 - "$ROUTE_WORKER_TICKS" "$NOW" <<'PY'
import json, sys
p, now = sys.argv[1], int(sys.argv[2])
with open(p, "a") as f:
    f.write(json.dumps({"t": now - 300, "w": "w6", "state": "busy", "why": "", "queued_ok": 5}) + "\n")
PY
run
chk "I4 a busy tick 5 min ago breaks the run: no line" '! has ASSIGN-IDLE'
reset; ticks 11; sed -i 's/assigned to #20/assigned to #21/' "$ROUTE_WORKER_TICKS"; run
chk "I5 card 21 not open: no line" '! has ASSIGN-IDLE'
# I6/I7 (#3529): the real gh path looks the card up in REPO (board),
# never PUBLIC_REPO (PR repo). Stub gh logs its args, prints OPEN.
mkdir -p "$T/bin"
printf '#!/bin/bash\necho "$*" >>"%s/gh.log"\necho OPEN\n' "$T" >"$T/bin/gh"
chmod +x "$T/bin/gh"
reset; ticks 11; : >"$T/gh.log"
OUT=$(env -u ALARM_CARD_STATE_CMD PATH="$T/bin:$PATH" REPO=board/x \
  PUBLIC_REPO=pub/y ALARM_NOW=$NOW python3 "$S" 2>&1)
GHLOG=$(cat "$T/gh.log")
chk "I6 gh path: line for w6, gh -R board/x, no pub/y" 'has "ASSIGN-IDLE: w6 assigned to open card #20" && grep -qF -- "-R board/x" <<<"$GHLOG" && ! grep -qF pub/y <<<"$GHLOG"'
reset; ticks 11; : >"$T/gh.log"
OUT=$(env -u ALARM_CARD_STATE_CMD -u REPO PATH="$T/bin:$PATH" \
  BOARD_CONFIG=$T/missing.env PUBLIC_REPO=pub/y ALARM_NOW=$NOW \
  python3 "$S" 2>&1 >/dev/null)
ERR=$OUT
OUT=$(env -u ALARM_CARD_STATE_CMD -u REPO PATH="$T/bin:$PATH" \
  BOARD_CONFIG=$T/missing.env PUBLIC_REPO=pub/y ALARM_NOW=$NOW \
  python3 "$S" 2>/dev/null)
chk "I7 no REPO: no line, one stderr line naming REPO" '! has ASSIGN-IDLE && [ "$(grep -c REPO <<<"$ERR")" = 1 ] && [ ! -s "$T/gh.log" ]'
echo "$P passed, $F failed"; [ "$F" = 0 ]
