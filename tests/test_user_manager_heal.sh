#!/bin/bash
# Tests for #1815: heal-user-manager, deploy-main's "not the commit's
# fault" path, and run-live-checks' per-PR probe. Fakes only: no live
# user manager, no live user-bus scope tool. DIR/state files drive them.
# H=, S=, L= override the scripts (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
H=${H:-$D/tools/heal-user-manager}
S=${S:-$D/tools/deploy-main}
L=${L:-$D/tools/run-live-checks}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.org
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.org
# fake systemctl: manager is "down" while $T/down exists; the fake
# busctl Reexecute removes it unless $T/stuck exists. $T/nobus = bus dead.
cat >"$T/sysctl" <<'X'
#!/bin/bash
if [ -e "$T/down" ]; then
  echo "Failed to connect to user scope bus via local transport: Connection refused" >&2
  exit 1
fi
[ "$1" = is-system-running ] && echo running
exit 0
X
cat >"$T/busctl" <<'X'
#!/bin/bash
[ ! -e "$T/nobus" ] || exit 1
if [ "$1" = call ] || [ "$2" = call ]; then
  echo "$*" >>"$T/bus.log"
  [ -e "$T/stuck" ] || rm -f "$T/down"
  echo "Remote peer disconnected" >&2; exit 1
fi
exit 0
X
cat >"$T/scope" <<'X'
#!/bin/bash
[ ! -e "$T/down" ]
X
printf '#!/bin/bash\necho "ALARM $*" >>"$T/log"\n' >"$T/alarm"
printf '#!/bin/bash\necho "PAIN $*" >>"$T/log"\n' >"$T/pain"
chmod +x "$T/sysctl" "$T/busctl" "$T/scope" "$T/alarm" "$T/pain"
export T SYSTEMCTL=$T/sysctl BUSCTL=$T/busctl SCOPE_CMD=$T/scope
export ALARM_CMD=$T/alarm PAIN_CMD=$T/pain SETTLE_S=0
reset() { rm -f "$T/down" "$T/stuck" "$T/nobus" "$T/bus.log"; : >"$T/log"; }
heal() { OUT=$("$H" "$@" 2>&1); RC=$?; }

reset; heal
chk "healthy: rc 0, silent, no Reexecute" '[ $RC = 0 ] && [ -z "$OUT" ] && [ ! -e $T/bus.log ] && [ ! -s $T/log ]'
reset; touch "$T/down"; heal
chk "refused + bus up: Reexecute once, healed, rc 0" '[ $RC = 0 ] && [ $(wc -l <$T/bus.log) = 1 ] && grep -q Reexecute $T/bus.log && [ ! -e $T/down ]'
chk "healed: pain + alarm say what it saw and did" 'grep -q "^PAIN.*--kind tool_crash" $T/log && grep -q "^ALARM.*Connection refused.*Reexecute once; manager answers" $T/log'
reset; touch "$T/down" "$T/stuck"; heal
chk "re-exec does not help: rc 1, ONE Reexecute, alarm, no loop" '[ $RC = 1 ] && [ $(wc -l <$T/bus.log) = 1 ] && grep -q "still down.*stopping" $T/log'
reset; touch "$T/down" "$T/nobus"; heal
chk "bus also dead: no Reexecute, alarm" '[ $RC = 1 ] && [ ! -e $T/bus.log ] && grep -q "bus does not answer" $T/log'
reset; touch "$T/down"; heal --probe
chk "--probe down: rc 1, prints why, never repairs" '[ $RC = 1 ] && echo "$OUT" | grep -q refused && [ ! -e $T/bus.log ]'
# scope probe fails while systemctl answers -> not the known failure
reset; printf '#!/bin/bash\nexit 1\n' >"$T/scope2"; chmod +x "$T/scope2"
OUT=$(SCOPE_CMD=$T/scope2 "$H" 2>&1); RC=$?
chk "scope probe fails alone: not repaired, alarm" '[ $RC = 1 ] && [ ! -e $T/bus.log ] && grep -q "not the known failure" $T/log'
# pain c-924: sudo !pam_session leaves XDG_RUNTIME_DIR unset; the
# fake fails like systemctl --user does then, unless it is set.
cat >"$T/sysctl3" <<'X'
#!/bin/bash
if [ -z "${XDG_RUNTIME_DIR:-}" ]; then
  echo 'Failed to connect to user scope bus via local transport: $DBUS_SESSION_BUS_ADDRESS and $XDG_RUNTIME_DIR not defined' >&2
  exit 1
fi
echo "$XDG_RUNTIME_DIR" >"$T/xdg-seen"; echo running
X
chmod +x "$T/sysctl3"; mkdir -p "$T/rt"
reset; rm -f "$T/xdg-seen"
OUT=$(env -u XDG_RUNTIME_DIR SYSTEMCTL=$T/sysctl3 USER_RUNTIME_DIR=$T/rt "$H" 2>&1); RC=$?
chk "no XDG_RUNTIME_DIR, runtime dir exists: uses it, rc 0, no pain" '[ $RC = 0 ] && [ "$(cat $T/xdg-seen)" = $T/rt ] && [ ! -s $T/log ]'
reset; rm -f "$T/xdg-seen"
OUT=$(XDG_RUNTIME_DIR=$T/keep SYSTEMCTL=$T/sysctl3 USER_RUNTIME_DIR=$T/rt "$H" 2>&1); RC=$?
chk "XDG_RUNTIME_DIR already set: kept as is" '[ $RC = 0 ] && [ "$(cat $T/xdg-seen)" = $T/keep ]'
reset
OUT=$(env -u XDG_RUNTIME_DIR SYSTEMCTL=$T/sysctl3 USER_RUNTIME_DIR=$T/none "$H" --probe 2>&1); RC=$?
chk "no runtime dir at all: --probe still says down" '[ $RC = 1 ] && echo "$OUT" | grep -q "not defined"'

# ---- deploy-main: a head is not rejected while the manager is down ----
mkdeploy() {
  W=$T/w; rm -rf "$W"; mkdir -p "$W/units" "$W/state"
  git init -q -b main "$W/seed"
  (cd "$W/seed" && echo a >a.sh && echo '[Service]' >u.service \
    && git add -A && git commit -qm one && git clone -q --bare . "$W/remote.git")
  git clone -q "$W/remote.git" "$W/live"; git clone -q "$W/remote.git" "$W/dev"
  echo old >"$W/units/u.service"
  export LIVE=$W/live REMOTE=origin STATE_DIR=$W/state UNIT_DIR=$W/units
  export CARD_CMD=true NOTE_CMD=true HEALTH_CMD='' XDG_STATE_HOME=$T/xdg
  export HEAL_CMD=$H
}
push() { git -C "$W/dev" add -A && git -C "$W/dev" commit -qm "$1" && git -C "$W/dev" push -q origin main; }
# a unit install that fails: the fake systemctl cannot fail daemon-reload
# here, so break the head with a syntax error (rollback path, #289).
mkdeploy; reset; echo 'if then' >"$W/dev/a.sh"; push bad
touch "$T/down" "$T/stuck"
OUT=$("$S" 2>&1); RC=$?
chk "down manager: head NOT in deploy-rejected" '[ $RC = 1 ] && [ ! -s $W/state/deploy-rejected.txt ]'
chk "down manager: logged + alarmed, not 'rejected'" 'grep -q "environment failure: user manager down, head not rejected" $W/state/deploy-main.log && grep -q "^ALARM.*environment failure" $T/log'
OUT=$("$S" 2>&1); RC=$?
chk "next tick retries the same head (alarms again)" '[ $RC = 1 ] && [ $(grep -c "^ALARM.*environment failure" $T/log) -ge 2 ]'
rm -f "$T/down" "$T/stuck"; : >"$T/log"
OUT=$("$S" 2>&1); RC=$?
chk "manager back, bad head: now rejected as before" '[ $RC = 1 ] && grep -q "$(git -C $W/dev rev-parse HEAD)" $W/state/deploy-rejected.txt'

# ---- run-live-checks: probe after each PR ----
R=$T/r; git init -q -b main "$R"; cd "$R" || exit 1
mkdir tests; printf 'exit 0\n' >tests/t_ok.sh
printf 'touch "%s/down"\n' "$T" >tests/t_break.sh
git add -A; git commit -qm base; OLD=$(git rev-parse HEAD)
git commit -q --allow-empty -m "#21 fine (#201)"
git commit -q --allow-empty -m "#22 breaker (#202)"
git commit -q --allow-empty -m "#23 after (#203)"
NEW=$(git rev-parse HEAD)
mkdir "$T/b"
printf 'Live check: bash tests/t_ok.sh\n' >"$T/b/201"
printf 'Live check: bash tests/t_break.sh\n' >"$T/b/202"
printf 'Live check: bash tests/t_ok.sh\n' >"$T/b/203"
printf '#!/bin/bash\ncat "%s/b/$1"\n' "$T" >"$T/body"
printf '#!/bin/bash\nexit 0\n' >"$T/say"
printf '#!/bin/bash\nexit 0\n' >"$T/card"
chmod +x "$T/body" "$T/say" "$T/card"
export PR_BODY_CMD=$T/body SAY_CMD=$T/say CARD_CMD=$T/card REPO=o/b PR_REPO=o/c
reset; export LIVE_CHECK_PROBE_CMD="$H --probe"
OUT=$("$L" "$OLD" "$NEW" 2>&1)
chk "PR that breaks the manager is named, once" '[ $(echo "$OUT" | grep -c "^ALARM live check of PR #202 broke the user manager$") = 1 ] && ! echo "$OUT" | grep -q "PR #201 broke" && ! echo "$OUT" | grep -q "PR #203 broke"'
reset; touch "$T/down"
OUT=$("$L" "$OLD" "$NEW" 2>&1)
chk "manager already down before: no blame" '! echo "$OUT" | grep -q "^ALARM"'
echo "passed $P, failed $F"; [ $F = 0 ]
