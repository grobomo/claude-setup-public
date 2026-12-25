#!/bin/bash
# hardening ssh + selinux scripts -> master-log: hardening.ssh-changed,
# hardening.selinux-changed, hardening.failed (#2987). No root, no sudo:
# fake sshd, systemctl, getent and setenforce in a temp dir.
# SSH=path / SEL=path override the scripts (mutation checks).
# shellcheck disable=SC2016,SC2034,SC2317  # checks are eval strings
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
SSH=${SSH:-$R/modules/hardening/ssh/enable-ssh-key-only-login.sh}
SEL=${SEL:-$R/modules/hardening/selinux/set-selinux-mode.sh}
T=$(mktemp -d /tmp/hardening-ml-XXXXXX)
trap 'rm -rf "$T"' EXIT
export MASTER_LOG_CMD=$R/tools/master-log MASTER_LOG_JOURNAL=0
export MASTER_LOG_DIR=$T/ml
J=$MASTER_LOG_DIR/master.jsonl
F=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; F=1; fi; }
B=$T/bin; mkdir -p "$B" "$T/etc/sshd_config.d" "$T/home/.ssh" "$T/root"
for t in systemctl systemd-run journalctl logger; do printf '#!/bin/sh\nexit 0\n' >"$B/$t"; done
printf '#!/bin/sh\n[ "$1" = is-active ] && exit 1\nexit 0\n' >"$B/systemctl"
printf '#!/bin/sh\necho "u:x:1:1::%s:/bin/sh"\n' "$T/home" >"$B/getent"
cat >"$B/sshd" <<'EOS'
#!/bin/sh
[ "$1" = -t ] && exit 0
f=$SSH_ETC/sshd_config.d/01-key-only-login.conf
[ -f "$f" ] && grep -v '^#' "$f" | tr A-Z a-z
exit 0
EOS
cat >"$B/setenforce" <<'EOS'
#!/bin/sh
case $1 in 1) echo Enforcing ;; 0) echo Permissive ;; esac >"$STATE/live"
EOS
printf '#!/bin/sh\ncat "$STATE/live"\n' >"$B/getenforce"
printf '#!/bin/sh\nexit 0\n' >"$B/fixfiles"; printf '#!/bin/sh\nexit 1\n' >"$B/ausearch"
chmod +x "$B"/*
ssh-keygen -q -t ed25519 -N "" -f "$T/k" && cp "$T/k.pub" "$T/home/.ssh/authorized_keys"
echo SELINUX=disabled >"$T/selconf"; echo Disabled >"$T/live"
export STATE=$T SSH_ETC=$T/etc SSH_TEST_NOROOT=1 SUDO_USER=u
export SELINUX_BIN=$B SELINUX_CONFIG=$T/selconf SELINUX_TEST_NOROOT=1 SELINUX_ROOTDIR=$T/root
NOW=1800000000
# same kind+subject within 10 min collapse, so each run is 11 min later
ssh_run() { NOW=$((NOW+660)); export MASTER_LOG_NOW=$NOW; printf 'yes\n' | PATH=$B:$PATH sh "$SSH" "$@" >/dev/null 2>&1; }
sel_run() { NOW=$((NOW+660)); export MASTER_LOG_NOW=$NOW; PATH=$B:$PATH sh "$SEL" "$@" >/dev/null 2>&1; }
n() { grep -c "$1" "$J" 2>/dev/null || true; }

ssh_run apply 1; RC=$?
chk "1 ssh apply: rc 0, one changed line, level 2" \
  '[ $RC = 0 ] && [ "$(n hardening.ssh-changed)" = 1 ] && grep -q "\"part\": *\"hardening\"" "$J" && grep -q "\"level\": *2" "$J" && grep -q "01-key-only-login.conf" "$J"'
rm -f "$T/etc/key-only-login-rollback.sh"   # trial confirmed
ssh_run apply 1; RC=$?
chk "2 ssh apply again, same settings: no new line" '[ $RC = 0 ] && [ "$(wc -l <"$J")" = 1 ]'
ssh_run undo; RC=$?
chk "3 ssh undo: second changed line" '[ $RC = 0 ] && [ "$(n hardening.ssh-changed)" = 2 ]'
ssh_run undo; RC=$?
chk "4 ssh undo with nothing to undo: no new line" '[ "$(wc -l <"$J")" = 2 ]'
rm "$T/home/.ssh/authorized_keys"; ssh_run apply 1; RC=$?
chk "5 ssh no key: rc 1, one failed line" '[ $RC = 1 ] && [ "$(n hardening.failed)" = 1 ] && [ "$(wc -l <"$J")" = 3 ]'

sel_run permissive; RC=$?
chk "6 selinux disabled->permissive: line, subject permissive" \
  '[ "$(n hardening.selinux-changed)" = 1 ] && grep hardening.selinux-changed "$J" | grep -q "\"subject\": *\"permissive\""'
echo SELINUX=permissive >"$T/selconf"; echo Permissive >"$T/live"   # after the reboot
sel_run enforcing 1; RC=$?
chk "7 selinux enforcing trial: line, subject enforcing" \
  '[ $RC = 0 ] && [ "$(n hardening.selinux-changed)" = 2 ] && grep hardening.selinux-changed "$J" | tail -1 | grep -q "\"subject\": *\"enforcing\""'
sel_run enforcing 1; RC=$?
chk "8 selinux enforcing while enforcing: failed line" '[ $RC = 1 ] && [ "$(n hardening.failed)" = 2 ]'
sel_run status; sel_run denials
chk "9 status and denials write nothing" '[ "$(wc -l <"$J")" = 6 ]'
L=$(wc -l <"$J")
MASTER_LOG_CMD=/nonexistent sel_run undo; RC=$?
chk "10 missing master-log: undo still works, no line" '[ $RC = 0 ] && [ "$(wc -l <"$J")" = "$L" ] && [ "$(cat "$T/live")" = Permissive ]'
exit $F
