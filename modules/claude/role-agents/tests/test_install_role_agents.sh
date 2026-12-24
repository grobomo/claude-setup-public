#!/bin/sh
# Tests for install-role-agents.sh (#991): fake systemctl logs calls.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$D/install-role-agents.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
cat > "$T/systemctl" <<'SH'
#!/bin/sh
echo "$*" >> "$LOG"
SH
chmod +x "$T/systemctl"
export SYSTEMCTL=$T/systemctl LOG=$T/log
export UNIT_DIR=$T/units STATE_DIR=$T/state
mkdir -p "$STATE_DIR"
fails=0
ck() { # ck NAME CONDITION-exit-code
  if [ "$2" -eq 0 ]; then echo "ok   $1"; else echo "FAIL $1"; fails=1; fi
}
t() { "$@" >/dev/null 2>&1 && return 0 || return 1; }

# dry run: no systemctl, no files
sh "$S" --dry-run >/dev/null
if [ ! -e "$LOG" ] && [ ! -e "$UNIT_DIR" ]; then r=0; else r=1; fi; ck "dry-run calls nothing" $r

# install (#2611): the planner runs from the clock; no units are written
sh "$S" >/dev/null
if [ ! -e "$LOG" ] && [ ! -e "$UNIT_DIR/role-agent-planner.timer" ]; then r=0; else r=1; fi; ck "install enables no timer, writes no unit" $r
if [ ! -e "$D/role-agent-planner.timer" ] && [ ! -e "$D/role-agent-planner.service" ]; then r=0; else r=1; fi; ck "planner units deleted from the repo" $r

# STOP-ALL blocks install, not uninstall
: > "$LOG"; touch "$STATE_DIR/STOP-ALL"
if ! t sh "$S"; then r=0; else r=1; fi; ck "STOP-ALL refuses install" $r
if [ ! -s "$LOG" ]; then r=0; else r=1; fi; ck "STOP-ALL: no calls" $r

# uninstall: nothing to disable, just a reload
: > "$LOG"
sh "$S" --uninstall >/dev/null
if [ "$(cat "$LOG")" = "--user daemon-reload" ]; then r=0; else r=1; fi; ck "uninstall: reload only" $r

rm -f "$STATE_DIR/STOP-ALL"
# #1889 upgrade: old watch-ci-failures and role-agent-ci units are
# disabled and removed (folded into ci-health.timer; #2529: the clock)
for n in watch-ci-failures role-agent-ci finish-deploy-requests role-agent-planner; do
  echo old > "$UNIT_DIR/$n.timer"; echo old > "$UNIT_DIR/$n.service"
done
: > "$LOG"
sh "$S" >/dev/null
for n in watch-ci-failures role-agent-ci role-agent-planner; do
  if grep -qx -- "--user disable --now $n.timer" "$LOG"; then r=0; else r=1; fi
  ck "upgrade disables $n.timer" $r
  if [ ! -e "$UNIT_DIR/$n.timer" ] && [ ! -e "$UNIT_DIR/$n.service" ]; then r=0; else r=1; fi
  ck "upgrade removes $n units" $r
done
if grep -q daemon-reload "$LOG" && ! grep -q 'enable' "$LOG"; then r=0; else r=1; fi
ck "upgrade reloads, enables nothing" $r
: > "$LOG"; sh "$S" >/dev/null
if ! grep -q 'disable' "$LOG"; then r=0; else r=1; fi; ck "next install: nothing to retire" $r

# bad flag
if ! t sh "$S" --bogus; then r=0; else r=1; fi; ck "bad flag rejected" $r
exit $fails
