#!/bin/sh
# Tests measure-disk.sh and setup-log-rotation.sh as REAL root in a
# container (real logrotate, fake systemctl; there is no systemd).
# Usage (CI does this; podman works the same as docker):
#   docker run --rm -v "$PWD:/w" -w /w almalinux:10.2 \
#     sh modules/system/maintenance/tests/test_setup_log_rotation.sh
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
[ "$(id -u)" = 0 ] || { echo "FATAL: root in a container/CI only"; exit 1; }
[ -f /.dockerenv ] || [ -f /run/.containerenv ] || [ "${CI:-}" = true ] || { echo "FATAL: container/CI only"; exit 1; }
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=$HERE/setup-log-rotation.sh
MS=$HERE/measure-disk.sh
command -v logrotate > /dev/null || dnf -y -q install logrotate > /dev/null
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
same() { [ "$(cat "$1")" = "$(cat "$2")" ]; }
# fake systemctl: log each call
# (root ignores test hooks and uses a fixed PATH, so replace the real
# one; this is a throwaway container)
printf '#!/bin/sh\necho "$*" >> %s/sc\n' "$T" > /usr/bin/systemctl
chmod +x /usr/bin/systemctl
# stock rsyslog stanza (as the el10 rsyslog package ships it)
mkdir -p /etc/logrotate.d /var/log
cat > /etc/logrotate.d/rsyslog <<'EOS'
/var/log/cron
/var/log/maillog
/var/log/messages
/var/log/secure
/var/log/spooler
{
    missingok
    sharedscripts
    postrotate
        /usr/bin/systemctl reload rsyslog.service >/dev/null 2>&1 || true
    endscript
}
EOS
cp /etc/logrotate.d/rsyslog "$T/rsyslog.stock"
# Before: the stock rsyslog stanza alone is fine
out=$(logrotate -d /etc/logrotate.d/rsyslog 2>&1); check "stock config parses" '[ $? -eq 0 ]'
cp "$T/rsyslog.stock" "$T/rsyslog.stock2"

# --- measure-disk ---
groupadd measgrp 2>/dev/null; mkdir -p /var/log/xx; echo hi > /var/log/xx/f
out=$(sh "$MS" measgrp 2>&1); rc=$?
F=/var/log/claude-disk/measure.txt
check "measure: runs, file 640 root:measgrp" '[ $rc -eq 0 ] && [ "$(stat -c "%a %U:%G" $F)" = "640 root:measgrp" ]'
check "measure: has df and du" 'grep -q "^## df /" $F && grep -q "/var/log/xx" $F'
out=$(sh "$MS" measgrp 2>&1); check "measure: twice, still one file" '[ $? -eq 0 ] && [ "$(ls -A /var/log/claude-disk | wc -l)" = 1 ]'
out=$(sh "$MS" nosuchgrp9 2>&1); check "measure: unknown group refused" '[ $? -ne 0 ]'
out=$(sh "$MS" 'a;b' 2>&1); check "measure: bad group name refused" '[ $? -ne 0 ]'
rm -rf /var/log/claude-disk; ln -s /tmp /var/log/claude-disk
out=$(sh "$MS" measgrp 2>&1); check "measure: symlinked dir refused" '[ $? -ne 0 ]'
rm -f /var/log/claude-disk

# --- apply ---
out=$(sh "$S" apply 2>&1); rc=$?
check "apply: exit 0" '[ $rc -eq 0 ]'
check "apply: secure left the rsyslog stanza" '! grep -qx /var/log/secure /etc/logrotate.d/rsyslog && grep -qx /var/log/cron /etc/logrotate.d/rsyslog'
check "apply: own stanzas" 'grep -qx "    size 200M" /etc/logrotate.d/claude-setup-sudo && grep -qx "    rotate 7" /etc/logrotate.d/claude-setup-secure && grep -qx "    rotate 7" /etc/logrotate.d/claude-setup-sudo && grep -q "create 0600 root root" /etc/logrotate.d/claude-setup-secure && grep -q "reload rsyslog" /etc/logrotate.d/claude-setup-secure'
check "apply: hourly timer drop-in" 'grep -qx OnCalendar=hourly /etc/systemd/system/logrotate.timer.d/50-claude-hourly.conf'
check "apply: tmpfiles 10d both" 'grep -q "^q /tmp .* 10d$" /etc/tmpfiles.d/tmp.conf && grep -q "^q /var/tmp .* 10d$" /etc/tmpfiles.d/tmp.conf'
check "apply: reloaded and restarted the timer" 'grep -qx "daemon-reload" $T/sc && grep -qx "restart logrotate.timer" $T/sc'
check "apply: saved the original once" 'same /var/lib/claude-disk/rsyslog.orig $T/rsyslog.stock'
check "apply: logrotate -d clean" 'out=$(logrotate -d /etc/logrotate.d 2>&1); [ $? -eq 0 ] && ! echo "$out" | grep -q "duplicate log entry"'
# --- idempotent ---
snap() { cat /etc/logrotate.d/rsyslog /etc/logrotate.d/claude-setup-* /etc/tmpfiles.d/tmp.conf /etc/systemd/system/logrotate.timer.d/*.conf | sha256sum; }
a=$(snap); out=$(sh "$S" apply 2>&1); b=$(snap)
check "apply twice: same files" '[ "$a" = "$b" ]'
check "apply twice: original still the stock one" 'same /var/lib/claude-disk/rsyslog.orig $T/rsyslog.stock'
# --- rotation makes a .gz (sparse 201M file crosses size 200M) ---
rm -f /var/log/sudo.log*; truncate -s 201M /var/log/sudo.log
out=$(logrotate -s "$T/state" /etc/logrotate.d/claude-setup-sudo 2>&1); rc=$?
check "rotate: .gz appears, new sudo.log is 0600 and small" '[ $rc -eq 0 ] && ls /var/log/sudo.log*.gz > /dev/null && [ "$(stat -c "%a %s" /var/log/sudo.log)" = "600 0" ]'
# --- #1088: two rotations on the same day (dateext) both succeed ---
# (the main config of the real host has dateext, line 15; same here)
printf 'dateext\ninclude /etc/logrotate.d/claude-setup-sudo\n' > "$T/main.conf"
rm -f /var/log/sudo.log*; truncate -s 201M /var/log/sudo.log
out=$(logrotate -s "$T/state2" "$T/main.conf" 2>&1); rc1=$?
sleep 1; truncate -s 201M /var/log/sudo.log
out=$(logrotate -s "$T/state2" "$T/main.conf" 2>&1); rc2=$?
check "rotate: 2nd rotation same day ok, 2 .gz" '[ $rc1 -eq 0 ] && [ $rc2 -eq 0 ] && [ "$(ls /var/log/sudo.log-*.gz | wc -l)" = 2 ]'
# old drop-in (no dateformat) is rewritten by apply
grep -v dateformat /etc/logrotate.d/claude-setup-sudo > "$T/old"; cp "$T/old" /etc/logrotate.d/claude-setup-sudo
out=$(sh "$S" apply 2>&1); check "apply: rewrites an old drop-in with dateformat" 'grep -qx "    dateformat -%Y%m%d-%s" /etc/logrotate.d/claude-setup-sudo && grep -qx "    dateformat -%Y%m%d-%s" /etc/logrotate.d/claude-setup-secure'
# a small file is NOT rotated (size rule)
echo x > /var/log/sudo.log; out=$(logrotate -s "$T/state" /etc/logrotate.d/claude-setup-sudo 2>&1)
check "rotate: small file left alone" '[ "$(cat /var/log/sudo.log)" = x ]'
# --- the duplicate trap: stock rsyslog + our secure stanza fails ---
cp "$T/rsyslog.stock" /etc/logrotate.d/rsyslog
out=$(sh "$S" check 2>&1); rc=$?
check "check: duplicate log entry is caught" '[ $rc -ne 0 ] && echo "$out" | grep -q "duplicate log entry"'
sh "$S" apply > /dev/null 2>&1
out=$(sh "$S" check 2>&1); check "check: fixed again" '[ $? -eq 0 ] && echo "$out" | grep -q "check ok"'
# --- apply fails and rolls back when another file also names sudo.log ---
printf '/var/log/sudo.log {\n    rotate 1\n}\n' > /etc/logrotate.d/zz-broken
out=$(sh "$S" apply 2>&1); rc=$?
check "apply: failing check rolls back" '[ $rc -ne 0 ] && [ ! -e /etc/logrotate.d/claude-setup-sudo ]'
rm -f /etc/logrotate.d/zz-broken
# --- rollback ---
sh "$S" apply > /dev/null 2>&1
out=$(sh "$S" rollback 2>&1); rc=$?
check "rollback: all gone, rsyslog stock again" '[ $rc -eq 0 ] && [ ! -e /etc/logrotate.d/claude-setup-sudo ] && [ ! -e /etc/logrotate.d/claude-setup-secure ] && [ ! -e /etc/tmpfiles.d/tmp.conf ] && [ ! -e /etc/systemd/system/logrotate.timer.d ] && same /etc/logrotate.d/rsyslog $T/rsyslog.stock'
out=$(sh "$S" rollback 2>&1); check "rollback twice: ok" '[ $? -eq 0 ]'
out=$(sh "$S" bogus 2>&1); check "bad command refused" '[ $? -ne 0 ]'
echo "passed=$pass failed=$fail"
[ "$fail" = 0 ]
