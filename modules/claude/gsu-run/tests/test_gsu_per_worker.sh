#!/usr/bin/env bash
# Tests for per-worker gsu runs (#292, decision 0057). No real root: the
# test re-runs itself in a user namespace where it is "root", with a
# private copy of /etc and a private /var/log. runuser, setfacl, chgrp,
# chown, systemctl and journalctl are stubs (one uid only exists there),
# so the file-mode and ACL checks are in test_claude_sudo_window.sh (CI).
# Usage: bash tests/test_gsu_per_worker.sh [SCRIPT_TO_TEST]
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=$(realpath "${1:-$HERE/claude-sudo-window.sh}")
if [ -z "${AGW_INNER:-}${GSU_PW_INNER:-}" ] && ! unshare -Urm true 2>/dev/null; then
  echo "SKIP: no user namespaces here"; exit 0
fi
if [ -z "${GSU_PW_INNER:-}" ]; then
  exec env GSU_PW_INNER=1 unshare -Urm bash "$0" "$SRC"
fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp -r --no-preserve=ownership /etc "$T/etc"; mount --bind "$T/etc" /etc
mount -t tmpfs t /var/log
mkdir -p "$T/bin" "$T/home"
for u in thuman:1000 tman:1001 tw2:1002 tw3:1003; do
  n=${u%%:*}; i=${u##*:}
  echo "$n:x:$i:0::$T/home/$n:/bin/sh" >> /etc/passwd
  mkdir -p "$T/home/$n/.local/state/claude-setup"
done
# stubs: runuser -u USER -- CMD runs CMD (the namespace has one uid)
printf '#!/bin/sh\nshift 3\nexec "$@"\n' > "$T/bin/runuser"
for c in setfacl chgrp chown systemctl journalctl; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/stub.log"\n' "$c" "$T" > "$T/bin/$c"
done
chmod +x "$T/bin"/*
PATH=$T/bin:$PATH
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
B=$SRC
plan() { printf '# Plan\n$ gsu-run %s\n' "$2" > "$T/home/$1/.local/state/claude-setup/sudo-plan.md"; }
LOG=/var/log/claude-sudo-window

out=$(SUDO_USER=thuman sh "$B" install tman tw2 tw3 2>&1); rc=$?
check "1 install: workers recorded" '[ $rc -eq 0 ] && grep -qx "WORKERS=tw2 tw3" /etc/claude-sudo-window.conf && grep -qx PLANUSER=tman /etc/claude-sudo-window.conf'
out=$(SUDO_USER=thuman sh "$B" install tman root 2>&1); rc=$?
check "1b install: root is not a worker" '[ $rc -ne 0 ]'
out=$(SUDO_USER=thuman sh "$B" install tw2 2>&1); rc=$?
check "1c install: 1 account, no workers (old form)" '[ $rc -eq 0 ] && ! grep -q WORKERS /etc/claude-sudo-window.conf'
SUDO_USER=thuman sh "$B" install tman tw2 tw3 >/dev/null 2>&1

plan tman 'echo from-tman'; plan tw3 'echo from-tw3'
out=$(echo yes | sh "$B" grant tw3 1 2>&1); rc=$?
check "2 grant tw3: runs tw3's plan, not tman's" '[ $rc -eq 0 ] && [[ "$out" == *from-tw3* ]] && [[ "$out" != *from-tman* ]] && [[ "$out" == *"account: tw3"* ]]'
D=$(find $LOG -maxdepth 1 -name "2*" | sort | tail -n 1)
check "2b run dir names the account; audit header too" '[ "$(cat $D/account)" = tw3 ] && grep -qx "account: tw3" $D/audit.md'
out=$(echo yes | sh "$B" grant tman 1 2>&1); rc=$?
check "2c default form still serves PLANUSER" '[ $rc -eq 0 ] && [[ "$out" == *from-tman* ]] && [[ "$out" == *"account: tman"* ]]'
out=$(echo yes | sh "$B" grant twx4 1 2>&1); rc=$?
check "3 account not in WORKERS: refused" '[ $rc -eq 1 ] && [[ "$out" == *"Unknown account"* ]]'
for a in thuman root '../x'; do
  out=$(echo yes | sh "$B" grant "$a" 1 2>&1); rc=$?
  check "3b $a is not a worker account" '[ $rc -eq 1 ] && [[ "$out" == *"Unknown account"* ]]'
done
out=$(echo yes | sh "$B" grant 5 2>&1)
check "3c a number is minutes, not an account" '[[ "$out" != *"Unknown account"* ]]'

printf '# Plan\n$ sudo true\n' > "$T/home/tw3/.local/state/claude-setup/sudo-plan.md"
ls /etc/sudoers.d > "$T/sd.before"
out=$(echo yes | sh "$B" grant tw3 1 2>&1); rc=$?
check "4 worker plan with a sudo line: refused, no sudoers file" '[ $rc -eq 1 ] && [[ "$out" == *"decision 0030"* ]] && [ "$(ls /etc/sudoers.d)" = "$(cat $T/sd.before)" ] && [ ! -e /etc/sudoers.d/90-claude-sudo-window ]'

# lock: first grant waits at "Type yes" on a pipe
plan tw2 'echo lock-test'
mkfifo "$T/yes"; sh "$B" grant tw2 1 < "$T/yes" > "$T/first.out" 2>&1 & pid=$!
exec 7> "$T/yes"
for _ in $(seq 50); do grep -q 'Type yes' "$T/first.out" 2>/dev/null && break; sleep 0.1; done
plan tw3 'echo second'
out=$(echo yes | sh "$B" grant tw3 1 2>&1); rc=$?
check "5 second grant while the first waits: in progress" '[ $rc -eq 1 ] && [[ "$out" == *"in progress"* ]] && [[ "$out" != *second* ]]'
echo yes >&7; exec 7>&-; wait $pid
check "5b first run finished after its yes" 'grep -q lock-test "$T/first.out"'

plan tw2 'sleep 20 & echo bg-started'
out=$(echo yes | sh "$B" grant tw2 1 2>&1); rc=$?
plan tw3 'echo after-bg'
out=$(echo yes | sh "$B" grant tw3 1 2>&1); rc=$?
check "6 a step that leaves a process behind does not hold the lock" '[ $rc -eq 0 ] && [[ "$out" == *after-bg* ]]'
pkill -f 'sleep 20' 2>/dev/null

plan tw2 'echo same-text'; plan tw3 'echo same-text'
o1=$(echo yes | sh "$B" grant tw2 1 2>&1); r1=$?
o2=$(echo yes | sh "$B" grant tw3 1 2>&1); r2=$?
plan tw2 'echo same-text'
o3=$(echo yes | sh "$B" grant tw2 1 2>&1); r3=$?
out="$o1 | $o2 | $o3"
check "7 same plan text: tw2 once, tw3 once, tw2 again refused" '[ $r1 -eq 0 ] && [ $r2 -eq 0 ] && [ $r3 -eq 1 ] && [[ "$o3" == *"already ran"* ]]'
check "7b used-plans rows carry the account" 'awk "NF != 3 { b = 1 } END { exit b }" $LOG/used-plans && grep -q " tw3$" $LOG/used-plans'
# an old row without an account blocks every account (back-compat)
plan tw3 'echo old-row'
h=$(printf '# Plan\n$ gsu-run echo old-row\n' | sha256sum | cut -d' ' -f1)
echo "$h 20200101-000000" >> $LOG/used-plans
out=$(echo yes | sh "$B" grant tw3 1 2>&1); rc=$?
check "7c old row with no account: refused for any account" '[ $rc -eq 1 ] && [[ "$out" == *"already ran"* ]]'

plan tw3 'echo copy-test'
echo yes | sh "$B" grant tw3 1 >/dev/null 2>&1
M=$T/home/tman/.local/state/claude-setup
check "8 worker run: copy for the manager, named with the account" 'ls $M/sudo-audits/*-tw3.md >/dev/null 2>&1 && grep -qx "account: tw3" $M/sudo-audits/*-tw3.md'
check "8b worker keeps its own copy" 'ls $T/home/tw3/.local/state/claude-setup/sudo-audits/*.md >/dev/null 2>&1'
check "8c manager gets an ACL on the run dir, not a group" 'grep -q "setfacl -m u:tman:rX" $T/stub.log'
check "9 log root is root 711 after runs of two accounts" '[ "$(stat -c %a $LOG)" = 711 ]'
check "9a manager gets list rights on the log root by ACL" 'grep -qx "setfacl -m u:tman:rx $LOG" $T/stub.log'
check "9b group is never put on the log root" '! grep -E "^chgrp .* $LOG\$" $T/stub.log'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
