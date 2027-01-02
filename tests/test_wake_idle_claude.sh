#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #5253: wake-idle-claude.sh calls the router with --tick-killed RC
# when the router step was killed (timeout rc 124/137), not on other
# rc; a failed router step never exits the script (no set -e; step
# returns the command's rc). Fake router, private tmux socket.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
WAKE=$ROOT/modules/claude/continuous-work/wake-idle-claude.sh
T=$(mktemp -d)
export STATE_DIR=$T/state TMUX_SOCKET=wic$$ WORK_SESSION=work
export BOARD_CMD=$T/ok SECRETARY_CMD=$T/ok FLOW_CMD=$T/ok
export SYSTEMCTL_CMD=false MERGE_TIMER_FILE=$T/mt
export ROUTE_ENABLED=1 ROUTE_CMD=$T/router
mkdir -p "$STATE_DIR"
trap 'rm -rf "$T"' EXIT INT TERM
printf '#!/bin/sh\nexit 0\n' > "$T/ok"; chmod +x "$T/ok"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
# fake router: log args; plain tick exits $RRC
cat > "$T/router" <<'R'
#!/bin/sh
echo "args:$*" >> "$T/calls"
[ -z "$1" ] && echo "env:$ROUTE_HOLDER:$ROUTE_TICK_LOCK_WAIT" >> "$T/calls"
[ -n "$1" ] && exit 0
exit "$RRC"
R
chmod +x "$T/router"; export T
run() { rm -f "$T/calls"; RRC=$1 sh "$WAKE" > "$T/out" 2>&1; cat "$T/calls" > "$T/c" 2>/dev/null; }
for k in 124 137; do
  run $k
  check "router rc $k: --tick-killed $k 960 called" 'grep -q "^args:--tick-killed $k 960$" "$T/c"'
  check "router rc $k: router ran, then the mark" '[ "$(grep -c "^args:" "$T/c")" = 2 ]'
done
for k in 0 1; do
  run $k
  check "router rc $k: no --tick-killed" '! grep -q tick-killed "$T/c"'
  check "router rc $k: router ran once" '[ "$(grep -c "^args:" "$T/c")" = 1 ]'
done
# #5379: the wake tick names itself and waits out a route-now pass (170 s)
run 0
check "plain tick: ROUTE_HOLDER=wake, lock wait 170" 'grep -q "^env:wake:170$" "$T/c"'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
