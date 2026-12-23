#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2317  # eval strings, call via ok
# install-hub.sh (#2553): a running user manager without the hub gid
# is restarted once; one with it is left alone; still missing after
# the restart -> exit 1 and the reboot line. Fake systemctl and fake
# ROOT/proc/PID/status files.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
I=$D/modules/hub/install-hub.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
U=$(id -un); ID=$(id -u)
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
# Fake systemctl: MainPID from T/pid; a user@ restart moves T/next
# to T/pid (the new manager's PID).
cat > "$T/sc" <<SC
#!/bin/sh
echo "\$*" >> $T/sc.log
case "\$1" in
  show) cat $T/pid ;;
  restart) case "\$2" in user@*) cp $T/next $T/pid ;; esac ;;
esac
SC
chmod +x "$T/sc"
setup() {  # PID-before groups, PID-after groups
  rm -rf "$T/r" "$T/sc.log"; mkdir -p "$T/r/etc" "$T/r/proc/100" "$T/r/proc/200"
  echo "claude-hub:x:977:$U" > "$T/r/etc/group"
  echo 100 > "$T/pid"; echo 200 > "$T/next"
  printf 'Name:\tsystemd\nGroups:\t%s\n' "$1" > "$T/r/proc/100/status"
  printf 'Name:\tsystemd\nGroups:\t%s\n' "$2" > "$T/r/proc/200/status"
}
run() { out=$(ROOT=$T/r SYSTEMCTL=$T/sc sh "$I" "$U" 2>&1); rc=$?; }
nres() { grep -cx "restart user@$ID.service" "$T/sc.log"; }

setup "10 9770" "10 977"; run
ok "gid missing: exits 0 ($out)" '[ $rc = 0 ]'
ok "gid missing: one restart" '[ "$(nres)" = 1 ]'
ok "gid missing: says why" 'printf "%s" "$out" | grep -qx "restart user@$ID: group claude-hub not active"'
ok "gid missing: ends Done" 'printf "%s" "$out" | tail -1 | grep -q "^Done:"'

setup "10 977" "10"; run
ok "gid present: exits 0" '[ $rc = 0 ]'
ok "gid present: no restart" '[ "$(nres)" = 0 ]'

setup "10" "10"; run
ok "still missing: exit 1" '[ $rc = 1 ]'
ok "still missing: reboot line" 'printf "%s" "$out" | grep -qx "group claude-hub still not active for $U: reboot"'
ok "still missing: one restart only" '[ "$(nres)" = 1 ]'
ok "still missing: no Done" '! printf "%s" "$out" | grep -q "^Done:"'

setup "10" "10"; echo 0 > "$T/pid"; run
ok "no manager running: no restart" '[ $rc = 0 ] && [ "$(nres)" = 0 ]'
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
