#!/bin/bash
# Offline tests for tools/deploy-main (#289). Remote = local bare
# repo; systemctl and the card/alarm commands are fakes that log.
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/deploy-main"}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.org
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.org
G() { git -C "$W/dev" "$@"; }
mk() {
  W=$T/w; rm -rf "$W"; mkdir -p "$W/units" "$W/state"
  git init -q -b main "$W/seed"
  (cd "$W/seed" && echo a >a.sh && echo '[Service]' >u.service \
    && git add -A && git commit -qm one \
    && git clone -q --bare . "$W/remote.git")
  git clone -q "$W/remote.git" "$W/live"
  git clone -q "$W/remote.git" "$W/dev"
  echo old >"$W/units/u.service"
  : >"$W/log"
  printf '#!/bin/bash\necho "$*" >>"$W/log"\n' >"$W/sysctl"
  printf '#!/bin/bash\necho "ALARM $*" >>"$W/log"\n' >"$W/alarm"
  printf '#!/bin/bash\necho "CARD $1 :: $2" >>"$W/log"\n' >"$W/card"
  chmod +x "$W/sysctl" "$W/alarm" "$W/card"
  export W LIVE=$W/live REMOTE=origin STATE_DIR=$W/state
  export UNIT_DIR=$W/units SYSTEMCTL=$W/sysctl ALARM_CMD=$W/alarm
  export CARD_CMD=$W/card HEALTH_CMD=
}
push() { G add -A && G commit -qm "$1" && G push -q origin main; }
run() { OUT=$("$S" 2>&1); RC=$?; }
head_of() { git -C "$W/live" rev-parse HEAD; }

mk; run
chk "nothing new: rc 0, silent, no reload" '[ $RC = 0 ] && [ -z "$OUT" ] && ! grep -q reload $W/log'
mk; echo 'echo hi' >"$W/dev/a.sh"; push two; run
chk "new commit: fast-forwarded" '[ $RC = 0 ] && [ "$(head_of)" = "$(G rev-parse HEAD)" ]'
chk "new commit: no alarm" '! grep -q ALARM $W/log'
mk; echo 'if then' >"$W/dev/a.sh"; push bad; before=$(head_of); run
chk "syntax error: rc 1, rolled back" '[ $RC = 1 ] && [ "$(head_of)" = "$before" ]'
chk "syntax error: alarm raised and filed" 'grep -q "ALARM.*syntax error in a.sh" $W/log && grep -q syntax $W/state/deploy-alarm.txt'
mk; echo x >"$W/dev/b.txt"; HEALTH_CMD='test ! -f b.txt' ; export HEALTH_CMD; push two; before=$(head_of); run
chk "failing HEALTH_CMD: rolled back + alarm" '[ "$(head_of)" = "$before" ] && grep -q "health check" $W/log'
chk "rollback removes the new file" '[ ! -e $W/live/b.txt ]'
mk; echo '[Service]
X=1' >"$W/dev/u.service"; push unit; run
chk "installed unit is copied + reloaded" 'grep -q X=1 $W/units/u.service && grep -q daemon-reload $W/log'
mk; echo '[Service]
X=1' >"$W/dev/u.service"; echo 'if then' >"$W/dev/a.sh"; push both; run
chk "rollback restores the old unit file" '[ "$(cat $W/units/u.service)" = "[Service]" ] && grep -q ALARM $W/log'
mk; echo y >"$W/dev/new.service"; push newunit; run
chk "unit not installed yet: not created" '[ ! -e $W/units/new.service ]'
mk; mkdir -p "$W/dev/modules/claude/sudo-window"; echo x >"$W/dev/modules/claude/sudo-window/g.sh"; echo 'if then' >"$W/dev/a.sh"; push root; run
chk "root path: card opened, names the file" 'grep -q "^CARD Needs gsu plan" $W/log && grep -q -- "- modules/claude/sudo-window/g.sh" $W/log'
run
run; run
chk "rejected commit: one card, one alarm, no retry" '[ $(grep -c "^CARD" $W/log) = 1 ] && [ $(grep -c "^ALARM" $W/log) = 1 ]'
echo 'echo fixed' >"$W/dev/a.sh"; push fix; run
chk "a newer fixed commit is deployed" '[ $RC = 0 ] && [ "$(head_of)" = "$(G rev-parse HEAD)" ]'
mk; mkdir -p "$W/dev/modules/claude/sudo-window"; echo 'if then' >"$W/dev/modules/claude/sudo-window/g.sh"; push rootbad; run
chk "root file is not syntax-checked (no rollback)" '[ $RC = 0 ] && ! grep -q ALARM $W/log'
mk; echo e >>"$W/live/a.sh"; echo 'echo n' >"$W/dev/c.sh"; push two; before=$(head_of); run
chk "local edit: not deployed, alarm" '[ $RC = 1 ] && [ "$(head_of)" = "$before" ] && grep -q "local edits" $W/log'
mk; echo l >"$W/live/l.txt"; git -C "$W/live" add l.txt; git -C "$W/live" commit -qm local; echo z >"$W/dev/z.txt"; push two; run
chk "diverged: not deployed, alarm" '[ $RC = 1 ] && grep -q "cannot fast-forward" $W/log'
mk; rm -rf "$W/live/.git"; run
chk "not a git clone: alarm, rc 1" '[ $RC = 1 ] && grep -q "not a git clone" $W/log'
mk; echo 'echo n' >"$W/dev/a.sh"; push two; exec 8>"$W/state/deploy-main.lock"; flock -n 8; before=$(head_of); run; exec 8>&-
chk "locked: second run does nothing" '[ $RC = 0 ] && [ "$(head_of)" = "$before" ]'
echo "passed $P, failed $F"; [ $F = 0 ]
