#!/bin/sh
# remove-admin-claude-copies.sh v1 (#807)
# Removes the admin's old copies of Claude's working files, 7 days
# after plan step 5 (wiki/plans/claude-user-migration.md). They were
# kept as rollback when copy-claude-files-to-user.sh copied them to
# Claude's account. Same item list: claude-user-items.txt.
# Installed as /usr/local/sbin/claude-remove-admin-claude-copies and
# run by the approval queue (wiki/queue/807.steps): check, then apply.
#
# Usage (as root):  sh remove-admin-claude-copies.sh [check|apply] [ADMIN [NAME]]
#   check   (default) one line per item: size, or "absent". Removes nothing.
#   apply   removes the items, then checks again: all must be "absent".
#   ADMIN   whose copies go. Default: USER= of /etc/claude-sudo-window.conf
#           (the human gsu records), so the public steps file holds no name.
#   NAME    Claude's account (still has the files). Default: PLANUSER=
#           of that file, else "claude".
# Refuses (exit 2), removing nothing, when:
#   - ADMIN's home is NAME's home (same path after realpath);
#   - an item's folder resolves (realpath) outside ADMIN's home, e.g.
#     ~/.config is a symlink into NAME's home: rm would hit NAME's files;
#   - NAME has no copy of an item ADMIN still has (no rollback left);
#   - a unit of ADMIN's ~/.config/systemd/user is enabled or active;
#   - apply only: a symlink in ADMIN's ~/.bashrc, ~/.bashrc.d or
#     ~/.tmux.conf points into an item (the shell would lose it).
# Exit: 0 ok, 1 items left after apply, 2 usage/refused.
# shellcheck disable=SC2088  # "~/" is printed on purpose, not expanded
set -eu
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
refuse() { box "REFUSED (nothing removed):" "$@"; exit 2; }
MODE=${1:-check}; ADMIN=${2:-}; NAME=${3:-}
case $MODE in check|apply) ;; *)
  box "Usage (as root):" "remove-admin-claude-copies.sh" "  [check|apply] [ADMIN [NAME]]"; exit 2 ;;
esac
[ "$(id -u)" = 0 ] || refuse "Needs root."
CONF=/etc/claude-sudo-window.conf
conf() { [ -f "$CONF" ] && sed -n "s/^$1=//p" "$CONF" | head -n 1; }
[ -n "$ADMIN" ] || ADMIN=$(conf USER || true)
[ -n "$NAME" ] || NAME=$(conf PLANUSER || true)
[ -n "$NAME" ] || NAME=claude
[ -n "$ADMIN" ] || refuse "No ADMIN given and no USER= in $CONF"
[ "$ADMIN" != "$NAME" ] || refuse "ADMIN and NAME are the same account: $ADMIN"
for u in "$ADMIN" "$NAME"; do
  id "$u" >/dev/null 2>&1 || refuse "No such account: $u"
  [ "$(id -u "$u")" != 0 ] || refuse "Account is root: $u"
done
AH=$(getent passwd "$ADMIN" | cut -d: -f6)
NH=$(getent passwd "$NAME" | cut -d: -f6)
for h in "$AH" "$NH"; do
  case $h in /*[!A-Za-z0-9/_.-]*|""|/) refuse "Odd home path: $h" ;; esac
  [ -d "$h" ] || refuse "Home missing: $h"
done
RA=$(realpath "$AH"); RN=$(realpath "$NH")
[ "$RA" != "$RN" ] || refuse "ADMIN's home is NAME's home: $RA"
case $RN/ in "$RA"/*) refuse "NAME's home is inside ADMIN's: $RN" ;; esac

# The item list: next to the script (repo), else where gsu-file puts it.
L=$(dirname "$0")/claude-user-items.txt
[ -f "$L" ] || L=/usr/local/share/claude-sudo-window/claude-user-items.txt
[ -f "$L" ] || refuse "No item list claude-user-items.txt"
ITEMS=$(grep -v '^#' "$L" | grep . || true)
[ -n "$ITEMS" ] || refuse "Item list is empty: $L"
for i in $ITEMS; do
  case $i in /*|*[!A-Za-z0-9/_.-]*|*..*) refuse "Odd item in $L: $i" ;; esac
done

there() { [ -e "$1" ] || [ -L "$1" ]; }
for i in $ITEMS; do
  there "$AH/$i" || continue
  # rm -rf removes a final symlink itself, never its target; only the
  # folders above it are followed. They must stay inside ADMIN's home.
  P=$(realpath "$(dirname "$AH/$i")")
  case $P/ in "$RA"/*) ;; *) refuse "~/$i: its folder is outside $AH ($P)" ;; esac
  there "$NH/$i" || refuse "$NAME has no ~/$i: no rollback left" "Check the copy (plan step 2) first."
done

# ADMIN's user units: none may be enabled (a link in *.wants) or
# active (user manager asked; no manager running = nothing active).
UD=$AH/.config/systemd/user
if [ -d "$UD" ] && [ ! -L "$UD" ]; then
  w=$(find "$UD" -path '*.wants/*' -print -quit)
  [ -z "$w" ] || refuse "Admin unit still enabled: ${w#"$AH"/}" "Run switch-claude-user.sh to-claude first."
  for f in "$UD"/*; do
    u=$(basename "$f")
    case $u in *.service|*.timer|*.path|*.socket) ;; *) continue ;; esac
    if systemctl --user -M "$ADMIN@" is-active --quiet "$u" 2>/dev/null; then
      refuse "Admin unit still active: $u" "Run switch-claude-user.sh to-claude first."
    fi
  done
fi

# Symlinks in ADMIN's shell setup that point into an item.
links=""
for s in .bashrc .bashrc.d .tmux.conf; do
  there "$AH/$s" || continue
  links="$links$(find "$AH/$s" -type l 2>/dev/null | while IFS= read -r l; do
    t=$(readlink -m "$l")
    for i in $ITEMS; do
      it=$(realpath -m "$AH/$i")
      case $t in "$it"|"$it"/*) printf ' ~/%s->~/%s' "${l#"$AH"/}" "$i" ;; esac
    done
  done)"
done

report() {
  n=0
  for i in $ITEMS; do
    if there "$AH/$i"; then
      echo "~/$i  $(du -sh "$AH/$i" 2>/dev/null | cut -f1)"; n=$((n+1))
    else
      echo "~/$i  absent"
    fi
  done
}
echo "Admin $ADMIN ($AH), Claude $NAME ($NH):"
report
for x in $links; do echo "SYMLINK into an item: $x"; done
if [ "$MODE" = check ]; then
  box "check: $n item(s) to remove." "Nothing removed. Next: apply."
  exit 0
fi
[ -z "$links" ] || refuse "Shell setup links into the items." "Replace them with real files first."
for i in $ITEMS; do
  there "$AH/$i" || continue
  rm -rf -- "${AH:?}/$i"; echo "removed ~/$i"
done
echo "After:"
report
[ "$n" = 0 ] || { box "PROBLEM: $n item(s) still there."; exit 1; }
box "OK: admin copies removed, all absent."
