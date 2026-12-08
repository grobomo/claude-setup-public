#!/bin/sh
# create-claude-user.sh v1
# Makes the Unix account Claude runs as: NOT an admin, no sudo rule,
# no password, private home. Then checks the admin's home is safe
# from it. Safe to run again (checks only, if the account exists).
#
# Usage (as root):  sh create-claude-user.sh ADMIN [NAME]
#   ADMIN  the human admin account (in wheel/sudo) to protect
#   NAME   Claude's account, default: claude
# Plan: wiki/plans/claude-unix-user.md (claude-setup), decision 0030:
# Claude gets root only through gsu runs the admin approves.
# Exit: 0 ok, 1 a check failed, 2 usage/unsupported.
set -eu
NAME=${2:-claude}
ADMIN=${1:-}
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
fail() { box "PROBLEM:" "$@"; exit 1; }
[ -n "$ADMIN" ] || { box "Usage (as root):" "sh create-claude-user.sh ADMIN [NAME]"; exit 2; }
[ "$(id -u)" = 0 ] || { box "Needs root:" "sudo sh create-claude-user.sh $ADMIN"; exit 2; }
case $NAME in *[!a-z0-9_-]*|"") box "Bad name: $NAME" "use a-z 0-9 _ -"; exit 2 ;; esac
id "$ADMIN" >/dev/null 2>&1 || fail "No such admin account:" "$ADMIN"
command -v useradd >/dev/null || { box "useradd not found." "(Alpine: apk add shadow)"; exit 2; }
# Run a test as NAME. No tool = no check: refuse, never guess (lesson 35).
if command -v runuser >/dev/null; then as() { runuser -u "$NAME" -- sh -c "$1"; }
elif command -v su >/dev/null; then as() { su -s /bin/sh -c "$1" "$NAME"; }
else box "runuser/su not found:" "install util-linux"; exit 2; fi

if id "$NAME" >/dev/null 2>&1; then
  echo "account $NAME exists: checking only"
else
  useradd -m -U -s /bin/sh "$NAME"
  echo "account $NAME created"
fi
usermod -L "$NAME" 2>/dev/null || passwd -l "$NAME" >/dev/null
H=$(getent passwd "$NAME" | cut -d: -f6)
chmod 700 "$H"

# Checks: Claude is not an admin, has no sudo rule, cannot touch ADMIN.
for g in wheel sudo admin; do
  id -nG "$NAME" | tr ' ' '\n' | grep -qx "$g" && fail "$NAME is in group $g." "Remove: gpasswd -d $NAME $g"
done
for f in /etc/sudoers /etc/sudoers.d/*; do
  [ -f "$f" ] || continue
  grep -v '^[[:space:]]*#' "$f" | grep -qw -- "$NAME" && fail "sudo rule for $NAME in" "$f"
done
AH=$(getent passwd "$ADMIN" | cut -d: -f6)
case $(stat -c %a "$AH") in
  700|750|710|711|751|755|705) ;;
  *) fail "$AH is writable by" "others ($(stat -c %a "$AH"))." "Fix: chmod 700 $AH" ;;
esac
as "test -w '$AH'" && fail "$NAME can write to $AH"
r="no"; as "ls '$AH' >/dev/null 2>&1" && r="YES (chmod 700 $AH)"
box "OK: $NAME ($(stat -c %a "$H") home, locked)" "not admin, no sudo rule," \
  "cannot write $AH" "can read $AH: $r"
