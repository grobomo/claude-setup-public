#!/usr/bin/env bash
# Tests for cl and claude-unattended (modules/claude/lock), using a fake claude and a private lock.
# Usage: tests/test_lock.sh [path-to-module-dir]
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
TOOLS=${1:-$(cd "$(dirname "$0")/.." && pwd)}
T=$(mktemp -d)
# Clean up even when interrupted (Lesson 28).
trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$T"' EXIT INT TERM
export CLAUDE_LOCK=$T/claude.lock CLAUDE_LOCK_LOG=$T/lock.log CLAUDE_UNIT=claude-locktest-$$
export CLAUDE_BIN=$T/fake-claude
# no tmux wrap by default (tests 8-11 turn it on with a fake tmux; real tmux is never used)
export CL_NO_TMUX=1 CL_TMUX_BIN=$T/fake-tmux
cat > "$T/fake-tmux" <<'EOF'
#!/usr/bin/env bash
# fake tmux: list-panes prints $FAKE_PANES; anything else echoes its args
[ "${1:-}" = list-panes ] && { [ -n "${FAKE_PANES:-}" ] && echo "$FAKE_PANES"; exit 0; }
echo "fake tmux: $*"
EOF
chmod +x "$T/fake-tmux"
cat > "$CLAUDE_BIN" <<'EOF'
#!/usr/bin/env bash
# fake claude: "sleep N" runs N seconds, anything else exits at once
[ "${1:-}" = sleep ] && exec -a "$0-sleeping" sleep "$2"
# "leak": leaves a tool child running after Claude exits (#306)
[ "${1:-}" = leak ] && { ( exec -a "$0-orphan" sleep "$2" ) >/dev/null 2>&1 & exit 0; }
# "tokenstate": prints only whether the token variable is set, never its value
[ "${1:-}" = tokenstate ] && { [ -n "${CLAUDE_CODE_OAUTH_TOKEN:-}" ] && echo "token: set" || echo "token: unset"; exit 0; }
echo "fake claude ran: $*"
EOF
chmod +x "$CLAUDE_BIN"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
# worker sessions have no user systemd bus: the scope checks skip (#1666)
case $(systemctl --user is-system-running 2>/dev/null) in
  running|degraded|starting|initializing) BUS=1 ;; *) BUS=0 ;; esac
cleanup() { systemctl --user stop "$CLAUDE_UNIT.scope" 2>/dev/null; pkill -f "$T/fake-claude" 2>/dev/null; jobs -p | xargs -r kill 2>/dev/null; }

# 1. Lock free: interactive starts.
out=$("$TOOLS/cl" hello 2>&1); rc=$?
check "1 interactive starts when lock is free" '[ $rc -eq 0 ] && [[ "$out" == *"fake claude ran: hello"* ]]'

# 2. Lock free: unattended starts.
"$TOOLS/claude-unattended" hi >/dev/null 2>&1; rc=$?
check "2 unattended starts when lock is free" '[ $rc -eq 0 ]'

# 3. Interactive running: unattended skips with 75.
"$TOOLS/cl" sleep 20 >/dev/null 2>&1 & sleep 1
"$TOOLS/claude-unattended" hi >/dev/null 2>&1; rc=$?
check "3 unattended skips (75) while interactive runs" '[ $rc -eq 75 ] && grep -q "SKIPPED" "$CLAUDE_LOCK_LOG"'

# 4. Interactive running: a second interactive is refused.
"$TOOLS/cl" hello >/dev/null 2>&1; rc=$?
check "4 second interactive is refused" '[ $rc -eq 1 ]'
cleanup; wait 2>/dev/null; sleep 1

# 5. Unattended running: interactive preempts it.
"$TOOLS/claude-unattended" sleep 60 >/dev/null 2>&1 & sleep 2
if [ $BUS = 1 ]; then
check "5a unattended scope is active" 'systemctl --user is-active --quiet "$CLAUDE_UNIT.scope"'
out=$("$TOOLS/cl" hello 2>&1); rc=$?
check "5b interactive preempts and runs" '[ $rc -eq 0 ] && [[ "$out" == *"fake claude ran: hello"* ]]'
check "5c unattended scope was stopped" '! systemctl --user is-active --quiet "$CLAUDE_UNIT.scope"'
else echo "skip 5a: no user systemd bus"; fi
cleanup; wait 2>/dev/null; sleep 1

# 6. Crash: kill -9 the lock holder; lock frees itself.
"$TOOLS/cl" sleep 60 >/dev/null 2>&1 & sleep 1
pkill -9 -f "$T/fake-claude" 2>/dev/null; sleep 1
"$TOOLS/claude-unattended" hi >/dev/null 2>&1; rc=$?
check "6 lock is free after kill -9 of holder" '[ $rc -eq 0 ]'

# 7. (#306) The lock follows cl, not Claude: after kill -9 of cl the lock is free.
"$TOOLS/cl" sleep 20 >/dev/null 2>&1 & W=$!; sleep 1
kill -9 "$W"; sleep 1
check "7 lock is free after kill -9 of the wrapper (cl holds it)" 'flock -n "$CLAUDE_LOCK" true'
cleanup; wait 2>/dev/null

# 7b (#306). A tool child that outlives Claude must not keep the lock
# (the watchdog would see "running" forever). cl holds the lock itself and
# closes fd 9 for Claude and its children.
"$TOOLS/cl" leak 20 >/dev/null 2>&1; sleep 1
pgrep -f "$T/fake-claude-orphan" >/dev/null || echo "      (setup problem: orphan not running)"
check "7b orphan child of an exited Claude does not hold the lock" 'flock -n "$CLAUDE_LOCK" true'
pkill -f "$T/fake-claude-orphan" 2>/dev/null; cleanup; wait 2>/dev/null

# 8. Refusal names the tmux session (holder's ancestor = pane pid = this shell).
"$TOOLS/cl" sleep 20 >/dev/null 2>&1 & sleep 1
out=$(FAKE_PANES="testsess $$" "$TOOLS/cl" hello 2>&1); rc=$?
check "8 refusal says: tmux attach -t testsess" '[ $rc -eq 1 ] && [[ "$out" == *"tmux attach -t testsess"* ]]'

# 9. Holder not in tmux: refusal says how to take over.
out=$(FAKE_PANES="" "$TOOLS/cl" hello 2>&1); rc=$?
check "9 refusal without tmux says kill + start again" '[ $rc -eq 1 ] && [[ "$out" == *"not in tmux"* ]] && [[ "$out" == *"start cl again"* ]]'

# 10. Outside tmux, lock held: refused BEFORE tmux starts (message stays visible).
out=$(env -u TMUX CL_NO_TMUX= FAKE_PANES="testsess $$" "$TOOLS/cl" hello 2>&1); rc=$?
check "10 outside tmux + busy: refused, no tmux started" '[ $rc -eq 1 ] && [[ "$out" == *"tmux attach -t testsess"* ]] && [[ "$out" != *"fake tmux:"* ]]'
cleanup; wait 2>/dev/null; sleep 1

# 11. Outside tmux, lock free: re-runs itself in tmux session "cl".
out=$(env -u TMUX CL_NO_TMUX= "$TOOLS/cl" hello 2>&1); rc=$?
check "11 outside tmux: wraps in tmux new-session -A -s cl" '[[ "$out" == *"fake tmux: new-session -A -s cl "*"/cl hello"* ]]'

# 12. Inside tmux: no wrap, Claude starts directly.
out=$(TMUX=/tmp/x,1,0 CL_NO_TMUX='' "$TOOLS/cl" hello 2>&1); rc=$?
check "12 inside tmux: no wrap" '[ $rc -eq 0 ] && [[ "$out" == *"fake claude ran: hello"* ]]'

# old paths (tools/cl, tools/claude-unattended) still work (card #42)
R=$(cd "$TOOLS/../../.." && pwd)
if [ -x "$R/tools/cl" ]; then
  out=$("$R/tools/cl" viawrapper 2>&1); rc=$?
  check "W1 tools/cl wrapper runs the module's cl" '[ $rc -eq 0 ] && [[ "$out" == *"fake claude ran: viawrapper"* ]]'
  out=$("$R/tools/claude-unattended" viawrapper 2>&1); rc=$?
  check "W2 tools/claude-unattended wrapper runs" '[ $rc -eq 0 ]'
fi
# cl exports the setup token from its file (#3382); the value is never printed
TH=$T/tokhome; mkdir -p "$TH/.config/claude-setup"
out=$(env -u CLAUDE_CODE_OAUTH_TOKEN HOME=$TH "$TOOLS/cl" tokenstate 2>&1)
check "T1 no token file: variable unset" '[[ "$out" == *"token: unset"* ]]'
echo "fake-secret-value" > "$TH/.config/claude-setup/claude-oauth-token"
out=$(env -u CLAUDE_CODE_OAUTH_TOKEN HOME=$TH "$TOOLS/cl" tokenstate 2>&1)
check "T2 token file: variable set, value not printed" '[[ "$out" == *"token: set"* ]] && [[ "$out" != *fake-secret* ]]'
# installer (aliases file)
H=$T/home; mkdir -p "$H"; echo 'for f in ~/.bashrc.d/*; do . "$f"; done' > "$H/.bashrc"
out=$(HOME=$H STATE_DIR='' sh "$TOOLS/install-lock.sh" 2>&1); rc=$?
check "I1 install: aliases point to this module, no placeholder" '[ $rc -eq 0 ] && grep -qF "alias cl=\"$TOOLS/cl --continue\"" "$H/.bashrc.d/claude-setup.sh" && ! grep -q "@LOCK_DIR@" "$H/.bashrc.d/claude-setup.sh" && [[ "$out" != *"does not read"* ]]'
HOME=$H STATE_DIR='' sh "$TOOLS/install-lock.sh" >/dev/null 2>&1
check "I2 reinstall keeps a backup, outside ~/.bashrc.d (it would be sourced)" '[ "$(ls "$H/.local/state/claude-setup/backups" | grep -c "claude-setup.sh.bak-")" -ge 1 ] && [ "$(ls "$H/.bashrc.d" | wc -l)" = 1 ]'
rm -f "$H/.bashrc.d/claude-setup.sh"; ln -s "$H/gone/claude-setup.sh" "$H/.bashrc.d/claude-setup.sh"
HOME=$H STATE_DIR='' sh "$TOOLS/install-lock.sh" >/dev/null 2>&1
check "I4 a (dangling) symlink is replaced by a real file, nothing written through it" '[ -f "$H/.bashrc.d/claude-setup.sh" ] && [ ! -L "$H/.bashrc.d/claude-setup.sh" ] && [ ! -e "$H/gone" ]'
HOME=$H sh "$TOOLS/install-lock.sh" undo >/dev/null 2>&1
check "I3 undo removes the aliases file" '[ ! -e "$H/.bashrc.d/claude-setup.sh" ]'
echo "---"; echo "passed $pass, failed $fail"
rm -rf "$T"
[ $fail -eq 0 ]
