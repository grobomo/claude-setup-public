#!/bin/bash
# #4149: setup-disk-root-caps.sh as non-root in a fake root dir:
# journald drop-in (SystemMaxUse=300M), journal check, dated sudo.log
# copies listed by logrotate -d, rollback. S=path overrides (mutations).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$D/modules/system/maintenance/setup-disk-root-caps.sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/var/log" "$T/etc/logrotate.d"
touch "$T/var/log/sudo.log-20261216" "$T/var/log/sudo.log-20261217"
echo data > "$T/var/log/sudo.log-20261216"
printf '#!/bin/sh\necho "$*" >> %s/calls\n' "$T" > "$T/sc"
printf '#!/bin/sh\necho "$*" >> %s/calls\n[ "$1" = --disk-usage ] && echo "Archived and active journals take up ${JU:-120.0M} in the file system."\nexit 0\n' "$T" > "$T/jc"
# fake logrotate -d: list each file the config globs, like the real one
cat > "$T/lr" <<EOS
#!/bin/bash
for f in $T/var/log/sudo.log-[0-9]*[0-9]; do echo "considering log \${f#$T}"; done
EOS
chmod +x "$T/sc" "$T/jc" "$T/lr"
run() { ROOT=$T SYSTEMCTL=$T/sc JOURNALCTL=$T/jc LOGROTATE=$T/lr sh "$S" "$@" 2>&1; }
fails=0
ck() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
run apply >/dev/null; rc=$?
ck "apply rc 0" '[ $rc = 0 ]'
ck "drop-in has SystemMaxUse=300M" 'grep -qx SystemMaxUse=300M "$T/etc/systemd/journald.conf.d/50-size.conf"'
ck "journald restarted, then vacuumed" 'grep -n . "$T/calls" | grep -q "restart systemd-journald" && grep -q "^--vacuum-size=300M" "$T/calls"'
ck "dated glob in logrotate file" 'grep -qF "/var/log/sudo.log-[0-9]*[0-9] {" "$T/etc/logrotate.d/claude-setup-sudo-dated" && grep -qx "    compress" "$T/etc/logrotate.d/claude-setup-sudo-dated"'
out=$(JU=900.0M run check); rc=$?
ck "check fails at 900M journal" '[ $rc != 0 ] && echo "$out" | grep -q "under 300"'
run check >/dev/null; ck "check ok at 120M" '[ $? = 0 ]'
run rollback >/dev/null; rc=$?
ck "rollback removes both files" '[ $rc = 0 ] && [ ! -e "$T/etc/systemd/journald.conf.d/50-size.conf" ] && [ ! -e "$T/etc/logrotate.d/claude-setup-sudo-dated" ]'
sh "$S" check >/dev/null 2>&1; ck "non-root without ROOT refused" '[ $? != 0 ]'
[ $fails = 0 ] && { echo "PASS all"; exit 0; }
echo "FAIL: $fails"; exit 1
