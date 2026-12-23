#!/bin/sh
# install-hub.sh: Phase 5 root install of the hub unit (#1983, part
# of #1728).
#
# Usage (as root, a gsu-run plan line):
#   sh install-hub.sh MANAGER [WORKER...]
# Makes the system user and group claude-hub, adds each account to
# the group (it may then connect to /run/claude-hub/hub.sock), makes
# one token per account (MANAGER role manager, the rest worker), never
# printed: /etc/claude-hub/tokens.d/ACCOUNT (the account, 0400) and
# the hub's map /etc/claude-hub/tokens.json (claude-hub, 0400).
# Also one worker token each for the system services clock and
# pain-responder (#2212): /etc/claude-hub/service-env/NAME.env (root,
# 0600; PID 1 reads EnvironmentFile= as root, so a DynamicUser needs no
# access) plus a drop-in NAME.service.d/10-hub-token.conf that points
# the unit at it (HUB_TOKEN for clock, HUB_AGENT_TOKEN for the
# responder; the file overrides Environment=HUB_TOKEN=clock, man
# systemd.exec EnvironmentFile=). Re-runs keep existing tokens. Installs the unit from its own folder
# and enables it. A member's open login sessions get the group only
# after a new login.
# Undo: systemctl disable --now claude-hub.service
#       rm /etc/systemd/system/claude-hub.service; systemctl daemon-reload
#       rm -rf /etc/claude-hub /var/lib/claude-hub (deletes the DB)
#       userdel claude-hub (removes the group and its members)
# Env (tests): ROOT (prefix for all paths, also ROOT/etc/group and
# ROOT/proc; account commands are then logged to ROOT/accounts.log,
# not run), SYSTEMCTL.
set -eu
[ $# -ge 1 ] || { echo "Usage: $0 MANAGER [WORKER...]" >&2; exit 2; }
for U in "$@"; do
  case $U in ""|*[!a-z0-9_-]*|-*) echo "Bad user: $U" >&2; exit 2;; esac
  [ "$U" != claude-hub ] || { echo "Bad user: $U" >&2; exit 2; }
  id -u "$U" >/dev/null 2>&1 || { echo "No such user: $U" >&2; exit 1; }
done
if [ "$(id -u)" = 0 ]; then
  # gsu runs steps with env -i; never let test hooks redirect a root
  # run (#1737).
  [ -z "${ROOT:-}${SYSTEMCTL:-}" ] || { echo "ROOT/SYSTEMCTL refused as root" >&2; exit 1; }
else
  [ -n "${ROOT:-}" ] || { echo "Run as root." >&2; exit 1; }
fi
R=${ROOT:-}
SC=${SYSTEMCTL:-systemctl}
HERE=$(cd "$(dirname "$0")" && pwd)
H=claude-hub
E=$R/etc/claude-hub
TD=$E/tokens.d
S=$R/etc/systemd/system
acct() {  # account and owner changes: logged in tests, run as root
  if [ -n "$R" ]; then echo "$*" >> "$R/accounts.log"; else "$@"; fi
}
# Refuse a symlink at every path written, chmodded or chowned here
# (#1737): a link would turn the write onto its target.
nolink() {
  for p in "$@"; do
    [ ! -L "$p" ] || { echo "Refused: $p is a symlink" >&2; exit 1; }
  done
}
nolink "$E" "$TD" "$E/tokens.json" "$E/tokens.json.tmp" \
  "$S/$H.service" "$S/$H.service.tmp" "$R/var/lib/$H"
for U in "$@"; do nolink "$TD/$U" "$TD/$U.tmp"; done
SE=$E/service-env
SVC="clock:HUB_TOKEN pain-responder:HUB_AGENT_TOKEN"
nolink "$SE"
for sv in $SVC; do
  n=${sv%%:*}
  nolink "$SE/$n.env" "$SE/$n.env.tmp" "$S/$n.service.d" \
    "$S/$n.service.d/10-hub-token.conf" "$S/$n.service.d/10-hub-token.conf.tmp"
done
if [ -n "$R" ] || ! getent passwd "$H" >/dev/null; then
  acct useradd --system --user-group --no-create-home \
    --home-dir /var/lib/$H --shell /sbin/nologin "$H"
fi
for U in "$@"; do acct usermod -aG "$H" "$U"; done
umask 077
mkdir -p "$E" "$TD" "$S"
chmod 0755 "$E" "$TD"
newtok() { python3 -I -c 'import secrets; print(secrets.token_hex(32))'; }
map=$E/tokens.json.tmp
: > "$map"
role=manager
sep='{'
for U in "$@"; do
  f=$TD/$U
  if [ -s "$f" ]; then
    t=$(cat "$f")
  else
    t=$(newtok)
    printf '%s\n' "$t" > "$f.tmp"
    mv "$f.tmp" "$f"
  fi
  case $t in *[!0-9a-f]*|"") echo "Bad token file: $f" >&2; exit 1;; esac
  chmod 0400 "$f"
  acct chown "$U:" "$f"
  printf '%s"%s": {"agent": "%s", "role": "%s"}' "$sep" "$t" "$U" "$role" >> "$map"
  sep=', '
  role=worker
done
# Service tokens (#2212): kept on re-run; never printed.
mkdir -p "$SE"
chmod 0700 "$SE"
for sv in $SVC; do
  n=${sv%%:*}; var=${sv#*:}
  f=$SE/$n.env
  t=
  if [ -s "$f" ]; then t=$(sed -n "s/^$var=//p" "$f"); fi
  if [ -z "$t" ]; then t=$(newtok); fi
  case $t in *[!0-9a-f]*|"") echo "Bad token file: $f" >&2; exit 1;; esac
  printf '%s=%s\n' "$var" "$t" > "$f.tmp"
  chmod 0600 "$f.tmp"
  mv "$f.tmp" "$f"
  mkdir -p "$S/$n.service.d"
  printf '[Service]\nEnvironmentFile=/etc/claude-hub/service-env/%s.env\n' "$n" > "$S/$n.service.d/10-hub-token.conf.tmp"
  chmod 0644 "$S/$n.service.d/10-hub-token.conf.tmp"
  mv "$S/$n.service.d/10-hub-token.conf.tmp" "$S/$n.service.d/10-hub-token.conf"
  printf '%s"%s": {"agent": "%s", "role": "worker"}' "$sep" "$t" "$n" >> "$map"
  sep=', '
done
printf '}\n' >> "$map"
python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))' "$map"
chmod 0400 "$map"
acct chown "$H:$H" "$map"
mv "$map" "$E/tokens.json"
install -m 0644 "$HERE/$H.service" "$S/$H.service.tmp"
mv "$S/$H.service.tmp" "$S/$H.service"
$SC daemon-reload
$SC enable "$H.service"
$SC restart "$H.service"
# New token files: a running responder restarts only if it runs
# (try-restart); the clock runs once so its mirror says "up". A
# failure there never fails the hub install.
$SC try-restart pain-responder.service || echo "Warning: pain-responder restart failed" >&2
if [ -e "$S/clock.service" ]; then
  $SC start clock.service || echo "Warning: clock start failed" >&2
fi
# A running user manager keeps the groups it started with (#2553):
# usermod reaches it only after a restart of userUID.service, so the
# account's services would get Errno 13 on the socket. Restart it only
# when the hub gid is missing; still missing -> reboot (ADR 0192;
# never loginctl terminate-user, Launchpad bug 1811295).
if [ -n "$R" ]; then
  gid=$(awk -F: -v g="$H" '$1==g{print $3}' "$R/etc/group" 2>/dev/null || true)
else
  gid=$(getent group "$H" | cut -d: -f3)
fi
mpid() { p=$($SC show -p MainPID --value "user@$1.service" 2>/dev/null) || p=0; echo "${p:-0}"; }
hasgid() {  # PID: 0 (no manager) counts as fine
  [ "$1" = 0 ] && return 0
  awk -v g="$gid" '$1=="Groups:"{for(i=2;i<=NF;i++)if($i==g)f=1}END{exit !f}' "$R/proc/$1/status" 2>/dev/null
}
for U in "$@"; do
  [ -n "$gid" ] || break
  uid=$(id -u "$U")
  hasgid "$(mpid "$uid")" && continue
  echo "restart user@$uid: group $H not active"
  $SC restart "user@$uid.service"
  if ! hasgid "$(mpid "$uid")"; then
    echo "group $H still not active for $U: reboot" >&2
    exit 1
  fi
done
echo "Done: $H.service on, $# account(s) in group $H"
