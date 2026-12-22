#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# Test install-phase2-units.sh (#1969) in a ROOT prefix with a fake
# systemctl: dirs, units, account edited in, watchdog off by default.
set -u
I=$(cd "$(dirname "$0")/.." && pwd)/modules/watchdog/install-phase2-units.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
U=$(id -un); H=$(getent passwd "$U" | cut -d: -f6)
printf '#!/bin/sh\necho "$*" >> %s/sc.log\n' "$T" > "$T/sc"; chmod +x "$T/sc"
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
S=$T/r/etc/systemd/system
out=$(ROOT=$T/r SYSTEMCTL=$T/sc sh "$I" "$U" 2>&1); rc=$?
ok "default run exits 0 ($out)" '[ $rc = 0 ]'
for f in clock.service clock.timer clock-failed.service watchdog.service watchdog.timer repair-run.service; do
  ok "installed $f 0644" '[ "$(stat -c %a "$S/$f" 2>/dev/null)" = 644 ]'
done
ok "User= is the account" 'grep -qx "User=$U" "$S/repair-run.service"'
ok "spool path is the account's" 'grep -qx "ReadWritePaths=$H/spool" "$S/repair-run.service"'
ok "no claude spool left" '! grep -q "/home/claude/spool" "$S/repair-run.service" || [ "$H" = /home/claude ]'
ok "spool 0700" '[ "$(stat -c %a "$T/r$H/spool")" = 700 ]'
ok "/var/lib/clock 0755" '[ "$(stat -c %a "$T/r/var/lib/clock")" = 755 ]'
ok "clock.timer enabled" 'grep -qx "enable --now clock.timer" "$T/sc.log"'
ok "watchdog off by default" '! grep -q watchdog.timer "$T/sc.log"'
: > "$T/sc.log"
ROOT=$T/r SYSTEMCTL=$T/sc sh "$I" "$U" watchdog >/dev/null 2>&1
ok "watchdog arg enables it" 'grep -qx "enable --now watchdog.timer" "$T/sc.log"'
ok "bad 2nd arg refused" '! ROOT=$T/r SYSTEMCTL=$T/sc sh "$I" "$U" rm >/dev/null 2>&1'
ok "bad user refused" '! ROOT=$T/r SYSTEMCTL=$T/sc sh "$I" "a;b" >/dev/null 2>&1'
ok "no user: usage" '! sh "$I" >/dev/null 2>&1'
# Symlinked spool (#1737): refused, target mode unchanged.
V=$T/victim; mkdir -m 0755 "$V"; rm -rf "$T/r$H/spool"; ln -s "$V" "$T/r$H/spool"
ok "symlink spool refused" '! ROOT=$T/r SYSTEMCTL=$T/sc sh "$I" "$U" >/dev/null 2>&1'
ok "symlink target mode unchanged" '[ "$(stat -c %a "$V")" = 755 ]'
[ $fails = 0 ] && echo "PASS" || echo "FAIL: $fails"
exit $((fails > 0))
