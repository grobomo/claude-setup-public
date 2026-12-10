#!/bin/sh
# setup-audit-log-reader-group.sh: let named users read the audit
# log without sudo (for the security digest's audit lines, #99).
#
# Usage (as root): sh setup-audit-log-reader-group.sh USER...
# Makes group GROUP (default auditread), adds USERs, sets auditd's
# log_group to it, opens /var/log/audit to the group (0750, read
# only), restarts auditd. Safe to run again. Users get the group
# at their next login (running services: after a reboot).
#
# Source: man auditd.conf (log_group); auditd is restarted with
# "service auditd restart": auditd.service has RefuseManualStop=yes
# (checked: systemctl show auditd -p RefuseManualStop).
# Env (tests): GROUP, AUDIT_CONF, AUDIT_DIR, RESTART (command).
set -eu
GROUP=${GROUP:-auditread}
CONF=${AUDIT_CONF:-/etc/audit/auditd.conf}
DIR=${AUDIT_DIR:-/var/log/audit}
RESTART=${RESTART:-service auditd restart}
[ $# -gt 0 ] || { echo "Usage: $0 USER..." >&2; exit 2; }
[ -f "$CONF" ] || { echo "No $CONF: is auditd installed?" >&2; exit 1; }
for u in "$@"; do
  id -u "$u" >/dev/null 2>&1 || { echo "No such user: $u" >&2; exit 1; }
done
getent group "$GROUP" >/dev/null || groupadd -r "$GROUP"
for u in "$@"; do usermod -aG "$GROUP" "$u"; done
if grep -qE '^log_group *=' "$CONF"; then
  sed -i -E "s/^log_group *=.*/log_group = $GROUP/" "$CONF"
else
  echo "log_group = $GROUP" >> "$CONF"
fi
grep -qx "log_group = $GROUP" "$CONF" || { echo "log_group not set" >&2; exit 1; }
chgrp "$GROUP" "$DIR"; chmod 0750 "$DIR"
$RESTART
# auditd sets the group on new logs; fix the rotated ones too
for f in "$DIR"/audit.log*; do [ -e "$f" ] && chgrp "$GROUP" "$f"; done
echo "Done: $GROUP can read $DIR ($*). Log in again (or reboot)."
