#!/bin/sh
# check-worker-live.sh (#2128, part of #1728): Phase 4 live checks
# C1-C3 of wiki/howto/phase4-exit-report.md for one worker account,
# as root (a gsu plan line), after install-hub.sh added the account.
#   sh check-worker-live.sh USER
# C1: sudo -u USER strips CLAUDE_ROLE RUN_ID HUB_SOCKET RUN_DIR; they
#     arrive only as `env VAR=... cmd` arguments.
# C2: systemd-run --user --scope true works as USER (linger).
# C3: USER can write the hub socket, and the MainPID of
#     user@UID.service lists the claude-hub gid (ADR 0192).
# Prints one ok/FAIL line per check; exit 1 if any failed.
# Env (tests, refused as root): SUDO, PROC (prefix for /proc),
# SYSTEMCTL, GETENT, SOCK.
set -u
U=${1:-}
case $U in ""|*[!a-z0-9_-]*|-*) echo "Usage: $0 USER" >&2; exit 2;; esac
if [ "$(id -u)" = 0 ]; then
  [ -z "${SUDO:-}${PROC:-}${SYSTEMCTL:-}${GETENT:-}${SOCK:-}" ] ||
    { echo "test env refused as root" >&2; exit 1; }
elif [ -z "${SUDO:-}" ]; then
  echo "Run as root." >&2; exit 1
fi
SUDO=${SUDO:-sudo} PROC=${PROC:-} SYSTEMCTL=${SYSTEMCTL:-systemctl}
GETENT=${GETENT:-getent} SOCK=${SOCK:-/run/claude-hub/hub.sock}
uid=$(id -u "$U" 2>/dev/null) || { echo "No such user: $U" >&2; exit 1; }
fails=0
bad() { echo "FAIL: $1"; fails=$((fails + 1)); }
VARS="CLAUDE_ROLE RUN_ID HUB_SOCKET RUN_DIR"

# C1
leak=$(env CLAUDE_ROLE=x RUN_ID=x HUB_SOCKET=x RUN_DIR=x \
  "$SUDO" -n -u "$U" -- env 2>&1 | grep -E '^(CLAUDE_ROLE|RUN_ID|HUB_SOCKET|RUN_DIR)=' | cut -d= -f1 | tr '\n' ' ')
got=$("$SUDO" -n -u "$U" -- env CLAUDE_ROLE=x RUN_ID=x HUB_SOCKET=x RUN_DIR=x env 2>&1)
miss=
for v in $VARS; do
  printf '%s\n' "$got" | grep -q "^$v=x$" || miss="$miss$v "
done
if [ -n "$leak" ]; then bad "C1 sudo kept: $leak"
elif [ -n "$miss" ]; then bad "C1 env args missing: $miss"
else echo "ok: C1 sudo strips $VARS; env args pass"; fi

# C2
if out=$("$SUDO" -n -u "$U" -- env XDG_RUNTIME_DIR="/run/user/$uid" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
    systemd-run --user --scope -q /usr/bin/true 2>&1); then  # ALLOW_LIVE_USER_BUS: worker bus is the point
  echo "ok: C2 systemd-run --user --scope exit 0"
else
  bad "C2 user scope failed: $(printf '%s' "$out" | head -n 2 | tr '\n' ' ')"
fi

# C3
if "$SUDO" -n -u "$U" -- test -w "$SOCK"; then echo "ok: C3 $U can write $SOCK"
else bad "C3 $U cannot write $SOCK"; fi
gid=$("$GETENT" group claude-hub | cut -d: -f3)
pid=$("$SYSTEMCTL" show -p MainPID --value "user@$uid.service" 2>/dev/null)
if [ -z "$gid" ]; then bad "C3 no group claude-hub"
elif [ -z "$pid" ] || [ "$pid" = 0 ]; then bad "C3 user@$uid.service not running"
elif sed -n 's/^Groups:[[:space:]]*//p' "$PROC/proc/$pid/status" | tr -s '[:blank:]' '\n' | grep -qx "$gid"; then
  echo "ok: C3 user@$uid.service has gid $gid"
else bad "C3 user@$uid.service lacks gid $gid (restart it, ADR 0192)"; fi

[ "$fails" = 0 ] && echo "ok: worker live check $U" || echo "FAIL: $fails"
exit $((fails > 0))
