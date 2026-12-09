#!/bin/sh
# Checks run as eval strings: shellcheck cannot see their use.
# shellcheck disable=SC2016,SC2034
# test-user-move-on-throwaway-host.sh
# Real (not faked) run of the #8 user move on a THROWAWAY host: makes
# two test accounts (fake admin + fake Claude), fake Claude files and
# one fake timer, then runs create -> copy -> switch to-claude ->
# back, checks each step, and deletes both accounts again.
# Plan: wiki/plans/claude-user-migration.md (rollback "test for real").
# Usage (as root, on a test VM only):
#   sh test-user-move-on-throwaway-host.sh
# Exit: 0 all pass, 1 a check failed, 2 not root / names in use.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
A=mtadmin; C=mtclaude
[ "$(id -u)" = 0 ] || { echo "needs root"; exit 2; }
for u in $A $C; do
  id "$u" >/dev/null 2>&1 && { echo "$u exists: clean up first"; exit 2; }
done
pass=0; fail=0
ok() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
us() { u=$1; shift; systemctl --user -M "$u@" "$@"; }
cleanup() {
  for u in $C $A; do
    loginctl disable-linger "$u" 2>/dev/null
    loginctl terminate-user "$u" 2>/dev/null
  done
  sleep 2
  for u in $C $A; do userdel -r "$u" 2>/dev/null; done
}
trap cleanup EXIT INT TERM

# Fake admin with Claude's files (paths mention the admin's home).
useradd -m -G wheel $A && passwd -l $A >/dev/null
AH=/home/$A
mkdir -p $AH/claude-setup $AH/.config/claude-setup \
  $AH/.claude/projects/-home-$A-claude-setup/memory \
  $AH/.config/systemd/user
echo "REPO=$AH/claude-setup" > $AH/.config/claude-setup/x.env
echo "remember me" > $AH/.claude/projects/-home-$A-claude-setup/memory/m.md
echo "admin's own file" > $AH/private.txt
U=$AH/.config/systemd/user
printf '[Service]\nType=oneshot\nExecStart=/bin/sh -c "id -un > %%h/ran-by"\n' > $U/claude-wake.service
printf '[Timer]\nOnActiveSec=1h\n[Install]\nWantedBy=timers.target\n' > $U/claude-wake.timer
printf '[Service]\nType=oneshot\nRemainAfterExit=yes\nExecStart=/bin/true\n' > $U/claude-work.service
chown -R $A:$A $AH
loginctl enable-linger $A; sleep 2
us $A daemon-reload; us $A enable --now claude-wake.timer >/dev/null 2>&1
ok "setup: fake timer runs for $A" '[ "$(us $A is-active claude-wake.timer)" = active ]'

sh "$D/create-claude-user.sh" $A $C >/tmp/mt-create.log 2>&1
ok "create: $C made, not in wheel" 'id $C >/dev/null && ! id -nG $C | grep -qw wheel'
CH=/home/$C
ok "create: $C cannot read admin home" '! runuser -u $C -- cat $AH/private.txt 2>/dev/null'

sh "$D/copy-claude-files-to-user.sh" $A $C >/tmp/mt-copy.log 2>&1; rc=$?
ok "copy: exit 0" '[ $rc = 0 ]'
ok "copy: files owned by $C" '[ "$(stat -c %U $CH/claude-setup)" = $C ]'
ok "copy: home path fixed in config" 'grep -qx "REPO=$CH/claude-setup" $CH/.config/claude-setup/x.env'
ok "copy: memory folder renamed" '[ -f $CH/.claude/projects/-home-$C-claude-setup/memory/m.md ]'
ok "copy: admin copy untouched" 'grep -q "$AH" $AH/.config/claude-setup/x.env'
ok "copy: admin private file not copied" '[ ! -e $CH/private.txt ]'

UNITS=claude-wake.timer sh "$D/switch-claude-user.sh" to-claude $A $C >/tmp/mt-switch.log 2>&1; rc=$?
ok "to-claude: exit 0" '[ $rc = 0 ]'
ok "to-claude: timer active for $C" '[ "$(us $C is-active claude-wake.timer)" = active ]'
ok "to-claude: timer off for $A" '[ "$(us $A is-enabled claude-wake.timer 2>/dev/null)" != enabled ]'
us $C start claude-wake.service; sleep 1
ok "to-claude: job really runs as $C" '[ "$(cat $CH/ran-by 2>/dev/null)" = $C ]'

UNITS=claude-wake.timer sh "$D/switch-claude-user.sh" back $A $C >/tmp/mt-back.log 2>&1
ok "back: timer active for $A again" '[ "$(us $A is-active claude-wake.timer)" = active ]'
ok "back: timer off for $C" '[ "$(us $C is-enabled claude-wake.timer 2>/dev/null)" != enabled ]'

echo "passed $pass, failed $fail (logs /tmp/mt-*.log)"
[ "$fail" = 0 ]
