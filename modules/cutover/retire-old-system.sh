#!/bin/bash
# retire-old-system.sh (#2148, Phase 6 step 9 of #1728; howto
# wiki/howto/retire-old-system.md). Run by gsu as root, never by a worker.
#   retire-old-system.sh [--dry-run | --undo] USER
# USER owns the manager session and its user units. Prints one line per
# unit: "NAME disabled | already disabled | absent" (undo: enabled).
# Refuses (exit 1, nothing changed) unless the board switch reads 'new'
# and Phase 5's last pair (builds) has 3 clean days (phase5-measure --clean).
# Also refuses (all modes, nothing changed) when USER's systemd user manager is unreachable.
# Steps: disable the timers in retire-timers.txt (incl. wake and route-now),
# take the keep-working-on-stop hook out of USER's Claude settings (backup
# kept). Ending the manager session stays a hand step (printed at the end).
# Idempotent. --undo re-enables only the units this script disabled (list
# in STATE/retire-old-system.disabled) and restores the settings backup;
# it needs no gate. --dry-run checks the gates and changes nothing.
# As root it touches nothing under USER's home itself: every read and write
# there (ledger, settings, backup, the two gate tools) runs as USER through
# runuser, a symlink at settings, backup or ledger is refused, and settings
# are written to a temp file then moved (#2148 review).
# Env (tests only; refused with every other RETIRE_* name when running as
# root): RETIRE_FAKE_ROOT=1 (test the refusal), RETIRE_NO_ROOT_CHECK=1, RETIRE_STATE (cutover STATE dir),
# RETIRE_SYSCTL (command taking systemctl --user args), RETIRE_SETTINGS,
# RETIRE_EVENTS (hub events file for phase5-measure), RETIRE_TIMERS (list).
# shellcheck disable=SC2016
set -u
here=$(dirname "$(readlink -f "$0")")
root=$(cd "$here/../.." && pwd)
mode=run user=
for a in "$@"; do
  case $a in
    --dry-run) mode=dry ;;
    --undo) mode=undo ;;
    -*) echo "usage: retire-old-system.sh [--dry-run|--undo] USER" >&2; exit 2 ;;
    *) user=$a ;;
  esac
done
case $user in
  '' | *[!A-Za-z0-9_-]*) echo "usage: retire-old-system.sh [--dry-run|--undo] USER" >&2; exit 2 ;;
esac
uid=$(id -u)
[ "${RETIRE_FAKE_ROOT:-}" = 1 ] && uid=0
if [ "$uid" = 0 ]; then
  bad=$(compgen -e | grep '^RETIRE_' | tr '\n' ' ')
  if [ -n "$bad" ]; then
    echo "refused: test variables are not allowed as root: $bad" >&2; exit 1
  fi
elif [ "${RETIRE_NO_ROOT_CHECK:-}" != 1 ]; then
  echo "refused: run as root (gsu)" >&2; exit 1
fi
# asu CMD...: run as USER when root, plain when under test
asu() {
  if [ "$uid" = 0 ] && [ "$(id -u)" = 0 ]; then runuser -u "$user" -- "$@"; else "$@"; fi
}
home=$(getent passwd "$user" | cut -d: -f6)
if [ -z "$home" ]; then echo "refused: no home directory for user '$user' (getent)" >&2; exit 1; fi
state=${RETIRE_STATE:-$home/.local/state/claude}
settings=${RETIRE_SETTINGS:-$home/.claude/settings.json}
timers=${RETIRE_TIMERS:-$here/retire-timers.txt}
export CUTOVER_STATE=$state
export PHASE5_EVENTS=${RETIRE_EVENTS:-$state/phase5-events.jsonl}
sctl() {
  if [ -n "${RETIRE_SYSCTL:-}" ]; then "$RETIRE_SYSCTL" "$@"
  else runuser -u "$user" -- env "XDG_RUNTIME_DIR=/run/user/$(id -u "$user")" systemctl --user "$@"; fi
}
ledger=$state/retire-old-system.disabled
bak=$settings.bak-retire
for f in "$settings" "$bak" "$ledger"; do
  if [ -L "$f" ]; then echo "refused: $f is a symlink" >&2; exit 1; fi
done

if [ "$mode" != undo ]; then
  sw=$(asu env "CUTOVER_STATE=$state" "$root/tools/cutover" get board 2>&1)
  if [ "$sw" != new ]; then
    echo "refused: board switch reads '$(printf '%s\n' "$sw" | tail -n 1 | cut -c1-300)', not 'new'" >&2; exit 1
  fi
  if ! out=$(asu env "CUTOVER_STATE=$state" "PHASE5_EVENTS=$PHASE5_EVENTS" "$root/tools/phase5-measure" --clean builds 2>&1); then
    echo "refused: builds gate failed (tools/phase5-measure --clean builds): $(printf '%s\n' "$out" | tail -n 1 | cut -c1-300)" >&2; exit 1
  fi
  echo "gates ok: board new, builds 3 clean days"
fi

# One call that must work, before any change, in every mode: when USER's
# systemd manager is unreachable every unit would read "absent" and the run
# would look like a clean retire while the old timers keep running.
if ! sctl list-unit-files --type=timer >/dev/null 2>&1; then
  echo "refused: cannot reach $user's systemd user manager" >&2; exit 1
fi
asu mkdir -p "$state" 2>/dev/null
while IFS= read -r t; do
  case $t in '' | '#'*) continue ;; esac
  if ! sctl list-unit-files "$t" 2>/dev/null | grep -q "^$t"; then
    echo "$t absent"; continue
  fi
  en=$(sctl is-enabled "$t" 2>/dev/null)
  if [ "$mode" = undo ]; then
    if asu grep -qx "$t" "$ledger" 2>/dev/null; then
      if sctl enable --now "$t" >/dev/null 2>&1; then echo "$t enabled"
      else echo "$t FAILED to enable"; fail=1; fi
    else echo "$t left as found"; fi
    continue
  fi
  if [ "$en" != enabled ]; then echo "$t already disabled"; continue; fi
  if [ "$mode" = dry ]; then echo "$t would disable"; continue; fi
  if sctl disable --now "$t" >/dev/null 2>&1; then
    asu grep -qx "$t" "$ledger" 2>/dev/null || asu sh -c 'echo "$1" >>"$2"' sh "$t" "$ledger"
    echo "$t disabled"
  else echo "$t FAILED to disable"; fail=1; fi
done <"$timers"

if [ "$mode" = undo ]; then
  if [ -f "$bak" ]; then
    if asu sh -c 'tmp=$(mktemp "$2.XXXXXX") && cp -p "$1" "$tmp" && mv -f "$tmp" "$2"' sh "$bak" "$settings"
    then echo "settings restored"; else echo "settings FAILED to restore"; fail=1; fi
  else echo "settings no backup"; fi
elif [ ! -f "$settings" ]; then
  echo "settings absent"
elif ! asu grep -q keep-working-on-stop "$settings"; then
  echo "settings hook already removed"
elif [ "$mode" = dry ]; then
  echo "settings would remove keep-working-on-stop hook"
else
  [ -f "$bak" ] || asu cp -p "$settings" "$bak"
  if asu python3 -I - "$settings" <<'PY'
import json, os, sys, tempfile
p = sys.argv[1]
d = json.load(open(p))
s = d.get("hooks", {}).get("Stop", [])
d.setdefault("hooks", {})["Stop"] = [g for g in s if "keep-working-on-stop" not in json.dumps(g)]
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(p), prefix=os.path.basename(p) + ".")
with os.fdopen(fd, "w") as f:
    json.dump(d, f, indent=2)
os.chmod(tmp, os.stat(p).st_mode & 0o7777)
os.replace(tmp, p)
PY
  then echo "settings hook removed"; else echo "settings FAILED"; fail=1; fi
fi
[ "$mode" = run ] && echo "by hand: end the manager session (/exit), then tools/check-no-long-claude"
exit "${fail:-0}"
