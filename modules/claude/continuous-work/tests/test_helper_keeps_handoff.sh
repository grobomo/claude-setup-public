#!/bin/bash
# #1833: a `claude -p` helper run must not show or archive handoff.md,
# shellcheck disable=SC2034  # o is read inside the eval strings of check()
# session-state.md or maintenance-result.md; a work session must, once.
# The "claude" ancestor is a fake script named claude (same match as
# headless() in keep-working-on-stop.py). Temp HOME (#776).
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
F=$HERE/../show-session-facts.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
export HOME=$T/home; mkdir -p "$HOME"
unset SESSION_HEADLESS CLAUDE_WORK_SESSION
ST=$T/st
mkdir -p "$T/bin" "$T/fx"
# fake claude: runs the hook as its child, passing its own args through
printf '#!/bin/sh\nsh "$FACTS" </dev/null\n' > "$T/bin/claude"
seed() { rm -rf "$ST"; mkdir -p "$ST"
  echo "restart notes" > "$ST/handoff.md"; printf '## User\nhi\n## Recent activity\nx\n' > "$ST/session-state.md"
  echo "maint done" > "$ST/maintenance-result.md"; }
run() { # run FAKE_ARGS... : hook under a fake claude with these args
  FACTS=$F STATE_DIR=$ST HANDOFF_FILE=$ST/handoff.md SESSION_STATE_FILE=$ST/session-state.md \
  PROJECT_DIR=$T PACE_CMD="" MEMHOGS_CMD="" BOARD_CMD="" FLEET_BUSY_CMD="" SECRETARY_CMD="" \
  SYSTEMCTL_CMD=false GSU_LOGROOT=$T/none sh "$T/bin/claude" "$@" 2>&1; }
untouched() { [ -s "$ST/handoff.md" ] && [ -s "$ST/session-state.md" ] && [ -s "$ST/maintenance-result.md" ] \
  && ! ls "$ST"/*.done-* "$ST"/*.shown >/dev/null 2>&1; }
seed; o=$(run -p --model x)
check "1 -p ancestor: no output, 3 files left in place" '[ -z "$o" ] && untouched'
seed; o=$(run --print)
check "2 --print ancestor: same" '[ -z "$o" ] && untouched'
seed; o=$(run --model x)
check "3 interactive ancestor: handoff + state shown, archived once" '[[ "$o" == *"restart notes"* && "$o" == *"SESSION STATE"* && "$o" == *"maint done"* ]] && [ ! -e "$ST/handoff.md" ] && [ ! -e "$ST/session-state.md" ] && [ ! -e "$ST/maintenance-result.md" ] && ls "$ST"/handoff.md.done-* >/dev/null'
run --model x >"$T/o3b"; o=$(cat "$T/o3b")
check "3b second session: not shown again" '[[ "$o" != *"restart notes"* ]]'
seed; o=$(CLAUDE_WORK_SESSION=1 run -p)
check "4 -p work session (CLAUDE_WORK_SESSION=1): shows and archives" '[[ "$o" == *"restart notes"* ]] && [ ! -e "$ST/handoff.md" ] && [ ! -e "$ST/session-state.md" ]'
seed; o=$(SESSION_HEADLESS=1 run --model x)
check "5 SESSION_HEADLESS=1 forces skip" '[ -z "$o" ] && untouched'
# route-start marks its -p worker runs as work sessions
check "6 route-start sets CLAUDE_WORK_SESSION=1 on the worker run" 'grep -q "export CLAUDE_WORK_SESSION=1; cd" "$HERE/../../../../tools/route-start"'
[ $fails -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
