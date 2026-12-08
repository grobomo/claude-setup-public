#!/usr/bin/env bash
# Tests for claude-sudo-window.sh. Needs root, systemd and journald, so it
# runs on a throwaway CI VM (GitHub ubuntu-latest), NEVER on a real server:
# it creates a test user and installs into /usr/local/sbin.
# Usage: sudo CI=true bash tests/test_claude_sudo_window.sh
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
[ "${CI:-}" = true ] && [ "$(id -u)" = 0 ] || { echo "FATAL: CI VM as root only"; exit 1; }
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=${1:-$HERE/claude-sudo-window.sh}
B=/usr/local/sbin/claude-sudo-window
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
U=cswtest; id $U >/dev/null 2>&1 || useradd -m $U
H=$(getent passwd $U | cut -d: -f6); S=$H/.local/state/claude-setup
mkdir -p "$S"; chown -R $U: "$H/.local"
as() { sudo -u $U -H "$@"; }
# install through the real installer, as the user would
mkdir -p "$H/.bashrc.d"; chown $U: "$H/.bashrc.d"
cp -r "$HERE" /tmp/csw-src; chmod -R a+rX /tmp/csw-src
echo "$U ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/89-csw-installer   # installer needs sudo
out=$(as sh /tmp/csw-src/install-claude-sudo-window.sh 2>&1); rc=$?
rm -f /etc/sudoers.d/89-csw-installer
check "0 installer: root copies + gsu commands linked" '[ $rc -eq 0 ] && [ "$(stat -c %U "$B")" = root ] && [ "$(stat -c %U /usr/local/share/claude-sudo-window/commands.sh)" = root ] && [ -L "$H/.bashrc.d/claude-sudo-window-commands.sh" ] && as bash -c ". $H/.bashrc.d/claude-sudo-window-commands.sh; type gsu" >/dev/null'
[ "$SRC" = "$HERE/claude-sudo-window.sh" ] || install -o root -g root -m 0755 "$SRC" $B

out=$(SUDO_USER=$U $B install 2>&1); rc=$?
check "1 install: boot cleanup enabled, user recorded" '[ $rc -eq 0 ] && systemctl is-enabled -q claude-sudo-window-cleanup.service && grep -qx "USER=$U" /etc/claude-sudo-window.conf'
out=$(as sudo -n true 2>&1); rc=$?
check "2 before a grant: no passwordless sudo" '[ $rc -ne 0 ]'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "3 no plan: refused" '[ $rc -eq 1 ] && [[ "$out" == *"No sudo plan"* ]]'
printf '# Plan\nWhy: test.\n$ sudo true\n$ sudo id -u\nHidden\033[2Jtext\n' > "$S/sudo-plan.md"; chown $U: "$S/sudo-plan.md"
out=$(echo no | $B grant 1 2>&1); rc=$?
check "4 answer no: nothing changes" '[ $rc -eq 3 ] && [ ! -e /etc/sudoers.d/90-claude-sudo-window ]'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "5 grant: plan shown, control codes stripped, rule in place" '[ $rc -eq 0 ] && [[ "$out" == *"sudo id -u"* ]] && ! printf "%s" "$out" | grep -q $'"'"'\033'"'"' && [ -e /etc/sudoers.d/90-claude-sudo-window ]'
check "6 rule file: root-owned, 0440, valid" '[ "$(stat -c %U:%a /etc/sudoers.d/90-claude-sudo-window)" = root:440 ] && visudo -cqf /etc/sudoers.d/90-claude-sudo-window'
out=$(as sudo -n true 2>&1); rc1=$?; out=$(as sudo -n id -u 2>&1); rc2=$?
check "7 window open: planned commands work without password" '[ $rc1 -eq 0 ] && [ "$out" = 0 ]'
as sudo -n touch /etc/cswtest-unplanned
check "8 marker readable by the user; status shows open" 'as cat /run/claude-sudo-window >/dev/null && [[ "$($B status)" == *OPEN* ]]'
echo "    waiting for the 1-minute expiry and the audit..."; sleep 60
for _ in $(seq 360); do [ -s "$S/sudo-audit-latest.md" ] && break; sleep 1; done
out=$(as sudo -n true 2>&1); rc=$?
check "9 after expiry: sudo needs a password again, rule gone" '[ $rc -ne 0 ] && [ ! -e /etc/sudoers.d/90-claude-sudo-window ]'
A=$S/sudo-audit-latest.md
check "10 audit copied to the user, lists commands" '[ -s "$A" ] && grep -q "true" "$A" && grep -q "id -u" "$A"'
out=$(cat "$A" 2>&1)   # shown if 11 fails
# Whole section, not -A3: sudo lines from the same second before the grant
# (installer, step 0) can come first (CI run 47972027399, 2026-12-08).
check "11 unplanned command flagged + ALERT file" 'sed -n "/NOT IN THE PLAN/,/^## Files/p" "$A" | grep -q "touch /etc/cswtest-unplanned" && [ -s "$S/ALERT-sudo-window" ]'
check "12 audit lists the changed /etc file" 'grep -q "/etc/cswtest-unplanned" "$A"'
check "12b audit ends with the plan as granted" 'sed -n "/^## Plan as granted/,\$p" "$A" | grep -q "sudo id -u"'
W=$(find "$S/sudo-audits" -name "*.md" 2>/dev/null | head -1)
check "12c per-window copy for the GitHub record, user-owned" '[ -n "$W" ] && cmp -s "$W" "$A" && [ "$(stat -c %U "$W")" = $U ]'
rm -f "$S/ALERT-sudo-window" "$A" /etc/cswtest-unplanned
out=$(echo yes | $B grant 5 2>&1)
out=$($B expire boot 2>&1); rc=$?
check "13 boot/early close: rule removed, timer stopped, audit written" '[ $rc -eq 0 ] && [ ! -e /etc/sudoers.d/90-claude-sudo-window ] && ! systemctl list-timers --all --no-legend | grep -q claude-sudo-window-expire && [ -s "$A" ]'
check "14 planned-only window: no ALERT" '[ ! -e "$S/ALERT-sudo-window" ]'
out=$(echo yes | $B grant 99 2>&1); rc=$?
check "15 more than 60 minutes: refused" '[ $rc -eq 1 ]'

# lost timer (seen 2026-12-06 during a systemd upgrade): NOTAFTER in the
# rule must end the grant even though the file stays in place
out=$(echo yes | $B grant 1 2>&1)
# does this sudo accept NOTAFTER? (sudo-rs does not)
echo "root ALL=(ALL) NOTAFTER=20990101000000Z ALL" > /tmp/csw-na; chmod 0440 /tmp/csw-na
if visudo -cqf /tmp/csw-na >/dev/null 2>&1; then NA=yes; else NA=no; fi; rm -f /tmp/csw-na
echo "    sudo: $(sudo -V | head -n 1); NOTAFTER supported: $NA"
if [ $NA = yes ]; then
  check "17 rule carries NOTAFTER in UTC" 'grep -Eq "NOTAFTER=[0-9]{14}Z NOPASSWD: ALL" /etc/sudoers.d/90-claude-sudo-window'
  systemctl stop 'claude-sudo-window-expire-*.timer'
  echo "    timer stopped by hand; waiting past the end time..."; sleep 65
  out=$(as sudo -n true 2>&1); rc=$?
  check "18 lost timer: rule file still there, sudo refuses anyway" '[ -e /etc/sudoers.d/90-claude-sudo-window ] && [ $rc -ne 0 ]'
else
  check "17 no NOTAFTER support: plain rule + warning shown" 'grep -qx "$U ALL=(ALL) NOPASSWD: ALL" /etc/sudoers.d/90-claude-sudo-window && [[ "$out" == *"no NOTAFTER"* ]]'
  echo "SKIP  18 lost-timer backstop needs NOTAFTER"
fi
out=$($B expire manual 2>&1)

# symlink attack: the user plants a link where root writes its copy
ln -sf /etc/cswtest-target "$S/sudo-audit-latest.md"; chown -h $U: "$S/sudo-audit-latest.md"
out=$(echo yes | $B grant 1 2>&1); out=$($B expire manual 2>&1)
check "16 planted symlink: root did not write through it" '[ ! -e /etc/cswtest-target ]'
journalctl -q --no-pager -t claude-sudo-window | tail -n 8
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
