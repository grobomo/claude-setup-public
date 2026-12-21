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

# install: order and content
sh "$S" >/dev/null
cat > "$T/want" <<'W'
--user daemon-reload
--user enable --now role-agent-planner.timer
--user enable --now finish-deploy-requests.timer
W
if cmp -s "$LOG" "$T/want"; then r=0; else r=1; fi; ck "install order" $r
if [ "$(ls "$UNIT_DIR" | wc -l)" -eq 4 ]; then r=0; else r=1; fi; ck "4 unit files" $r
if grep -q "ExecStart=.*$D/refill-backlog-from-plans.py" "$UNIT_DIR/role-agent-planner.service"; then r=0; else r=1; fi; ck "path rewritten" $r
if ! grep -q '%h/claude-setup/' "$UNIT_DIR"/*.service; then r=0; else r=1; fi; ck "no old path left" $r
# #1006: no WorkingDirectory = cwd is $HOME, gh finds no repo
for u in "$D"/*.service; do
  n=$(basename "$u")
  [ "$n" = finish-deploy-requests.service ] && continue
  if grep -q '^WorkingDirectory=%h/claude-setup/modules/claude/role-agents$' "$u"; then r=0; else r=1; fi
  ck "$n ships WorkingDirectory" $r
  if grep -q "^WorkingDirectory=$D\$" "$UNIT_DIR/$n"; then r=0; else r=1; fi
  ck "$n WorkingDirectory rewritten" $r
done

# #1169: finish-deploy-requests runs tools/ at the repo root, every path rewritten
U=$UNIT_DIR/finish-deploy-requests.service
R=${D%/modules/claude/role-agents}
if grep -q "^WorkingDirectory=$R\$" "$U" && grep -q "ExecStart=.* $R/tools/finish-deploy-requests --latest\$" "$U"; then r=0; else r=1; fi
ck "finish-deploy-requests uses repo root" $r
if grep -q '^OnUnitActiveSec=15min$' "$UNIT_DIR/finish-deploy-requests.timer" && grep -q '^OnBootSec=5min$' "$UNIT_DIR/finish-deploy-requests.timer"; then r=0; else r=1; fi
ck "finish-deploy-requests timer 15min" $r

# second install: files unchanged, no daemon-reload
: > "$LOG"
cp -p "$UNIT_DIR/role-agent-planner.timer" "$T/before"
sleep 1
sh "$S" >/dev/null
if ! grep -q daemon-reload "$LOG"; then r=0; else r=1; fi; ck "2nd install: no reload" $r
if [ -n "$(find "$UNIT_DIR/role-agent-planner.timer" -newer "$T/before")" ]; then r=1; else r=0; fi
ck "2nd install: files untouched" $r

# STOP-ALL blocks install, not uninstall
: > "$LOG"; touch "$STATE_DIR/STOP-ALL"
if ! t sh "$S"; then r=0; else r=1; fi; ck "STOP-ALL refuses install" $r
if [ ! -s "$LOG" ]; then r=0; else r=1; fi; ck "STOP-ALL: no calls" $r

# uninstall dry run keeps files
sh "$S" --uninstall --dry-run >/dev/null
if [ "$(ls "$UNIT_DIR" | wc -l)" -eq 4 ] && [ ! -s "$LOG" ]; then r=0; else r=1; fi; ck "uninstall dry-run" $r

# uninstall: disable first, then remove, then reload
sh "$S" --uninstall >/dev/null
cat > "$T/want" <<'W'
--user disable --now role-agent-planner.timer
--user disable --now finish-deploy-requests.timer
--user daemon-reload
W
if cmp -s "$LOG" "$T/want"; then r=0; else r=1; fi; ck "uninstall order" $r
if [ -z "$(ls "$UNIT_DIR")" ]; then r=0; else r=1; fi; ck "units removed" $r

rm -f "$STATE_DIR/STOP-ALL"
# #1889 upgrade: old watch-ci-failures and role-agent-ci units are
# disabled and removed (folded into ci-health.timer)
for n in watch-ci-failures role-agent-ci; do
  echo old > "$UNIT_DIR/$n.timer"; echo old > "$UNIT_DIR/$n.service"
done
: > "$LOG"
sh "$S" >/dev/null
for n in watch-ci-failures role-agent-ci; do
  if grep -qx -- "--user disable --now $n.timer" "$LOG"; then r=0; else r=1; fi
  ck "upgrade disables $n.timer" $r
  if [ ! -e "$UNIT_DIR/$n.timer" ] && [ ! -e "$UNIT_DIR/$n.service" ]; then r=0; else r=1; fi
  ck "upgrade removes $n units" $r
done
if grep -q daemon-reload "$LOG" && [ "$(tail -1 "$LOG")" = "--user enable --now finish-deploy-requests.timer" ]; then r=0; else r=1; fi
ck "upgrade reloads, then enables" $r
: > "$LOG"; sh "$S" >/dev/null
if ! grep -q 'disable' "$LOG"; then r=0; else r=1; fi; ck "next install: nothing to retire" $r

# bad flag
if ! t sh "$S" --bogus; then r=0; else r=1; fi; ck "bad flag rejected" $r
exit $fails
