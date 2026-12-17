#!/usr/bin/env bash
# Tests for add-gsu-workers.sh (#603). No real root: the test re-runs
# itself in a user namespace where it is "root", with private /etc and
# /usr/local/sbin. The gsu install is a stub that records its arguments;
# the last check runs the real gsu install (stubbed systemctl/setfacl).
# "Owned by someone else" cannot be tested here (one uid): CI-less gap.
# Usage: bash tests/test_add_gsu_workers.sh [SCRIPT_TO_TEST]
# shellcheck disable=SC2016,SC2034,SC2086
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=$(realpath "${1:-$HERE/add-gsu-workers.sh}")
GSUSRC=$HERE/claude-sudo-window.sh
if [ -z "${AGW_INNER:-}${GSU_PW_INNER:-}" ] && ! unshare -Urm true 2>/dev/null; then
  echo "SKIP: no user namespaces here"; exit 0
fi
if [ -z "${AGW_INNER:-}" ]; then
  exec env AGW_INNER=1 unshare -Urm bash "$0" "$SRC"
fi
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp -r --no-preserve=ownership /etc "$T/etc"; mount --bind "$T/etc" /etc
mount -t tmpfs t /var/log
mkdir -p "$T/bin" "$T/sbin"; mount --bind "$T/sbin" /usr/local/sbin
# own account list: the host may have claude<N> accounts too
: > /etc/passwd; echo "root:x:0:0::/root:/bin/sh" >> /etc/passwd
for u in thuman:1000 tman:1001 tw2:1002 tw3:1003 Odd:1004 claude2:1005 claude3:1006 claude7:500 claudeX:1007 claude4:1008; do
  echo "${u%%:*}:x:${u##*:}:0::/nonexistent:/bin/sh" >> /etc/passwd
done
for c in setfacl chgrp chown systemctl journalctl; do
  printf '#!/bin/sh\nexit 0\n' > "$T/bin/$c"; chmod +x "$T/bin/$c"
done
PATH=$T/bin:$PATH
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
CFG=/etc/claude-gsu-workers.conf
GSU=/usr/local/sbin/claude-sudo-window
stub() { printf '#!/bin/sh\necho "SU=$SUDO_USER ARGS=$*" > %s/gsu.args\n' "$T" > $GSU; chmod 755 $GSU; }
conf() { printf '%s\n' "$@" > $CFG; chmod 644 $CFG; }
stub; echo "USER=thuman" > /etc/claude-sudo-window.conf
run() { sh "$SRC" "$@" 2>&1; }

conf 'PLANUSER=tman' '# note' 'WORKER=tw2' 'WORKER=tw3'
rm -f $T/gsu.args; out=$(run); rc=$?
check "1 good config: gsu install PLANUSER WORKERS, human kept" '[ $rc -eq 0 ] && [ "$(cat $T/gsu.args)" = "SU=thuman ARGS=install tman tw2 tw3" ]'
out=$(run tw2); rc=$?
check "2 an argument is refused" '[ $rc -ne 0 ] && [[ "$out" == *"no arguments"* ]]'
bad() { conf "$@"; rm -f $T/gsu.args; out=$(run); rc=$?; [ $rc -ne 0 ] && [ ! -e $T/gsu.args ]; }
check "3 missing account: refused, gsu not called" 'bad PLANUSER=tman WORKER=nobodyhere'
check "3b root as worker refused" 'bad PLANUSER=tman WORKER=root'
check "3c shell syntax in a name refused" 'bad PLANUSER=tman "WORKER=tw2;id"'
check "3c2 existing but badly spelled name refused" 'bad PLANUSER=tman WORKER=Odd'
check "3d no workers refused" 'bad PLANUSER=tman'
check "3e no PLANUSER refused" 'bad WORKER=tw2'
check "3f PLANUSER also a worker refused" 'bad PLANUSER=tman WORKER=tman'
check "3g duplicate worker refused" 'bad PLANUSER=tman WORKER=tw2 WORKER=tw2'
check "3h unknown key refused" 'bad PLANUSER=tman WORKER=tw2 EVIL=tw3'
conf PLANUSER=tman WORKER=tw2; chmod 666 $CFG; rm -f $T/gsu.args; out=$(run); rc=$?
check "4 world-writable config refused" '[ $rc -ne 0 ] && [[ "$out" == *writable* ]] && [ ! -e $T/gsu.args ]'
# no config: derive from gsu's conf (PLANUSER) + claude<N> accounts
rm -f $CFG; stub
echo "USER=thuman" > /etc/claude-sudo-window.conf
rm -f $T/gsu.args; out=$(run); rc=$?
check "5 no config, no PLANUSER in gsu conf: refused" '[ $rc -ne 0 ] && [[ "$out" == *PLANUSER* ]] && [ ! -e $T/gsu.args ]'
printf 'USER=thuman\nPLANUSER=claude4\n' > /etc/claude-sudo-window.conf
rm -f $T/gsu.args; out=$(run); rc=$?
check "5b no config: derives claude<N> workers, skips PLANUSER, uid<1000, odd names" '[ $rc -eq 0 ] && [ "$(cat $T/gsu.args)" = "SU=thuman ARGS=install claude4 claude2 claude3" ]'
printf 'USER=thuman\nPLANUSER=tman\n' > /etc/claude-sudo-window.conf
out=$(run); rc=$?
check "5c PLANUSER tman: workers are the claude<N> accounts only" '[ $rc -eq 0 ] && [ "$(cat $T/gsu.args)" = "SU=thuman ARGS=install tman claude2 claude3 claude4" ]'
printf 'USER=thuman\nPLANUSER=nobodyhere\n' > /etc/claude-sudo-window.conf
rm -f $T/gsu.args; out=$(run); rc=$?
check "5d no config, PLANUSER account missing: refused" '[ $rc -ne 0 ] && [ ! -e $T/gsu.args ]'
echo "USER=thuman" > /etc/claude-sudo-window.conf
conf PLANUSER=tman WORKER=tw2; rm -f $GSU; out=$(run); rc=$?
check "6 gsu not installed refused" '[ $rc -ne 0 ]'

# real gsu install, stubbed systemctl/setfacl
cp "$GSUSRC" $GSU; chmod 755 $GSU
conf PLANUSER=tman WORKER=tw2 WORKER=tw3
out=$(run); rc=$?
check "7 real gsu: conf lists the workers, human unchanged" '[ $rc -eq 0 ] && grep -qx "WORKERS=tw2 tw3" /etc/claude-sudo-window.conf && grep -qx PLANUSER=tman /etc/claude-sudo-window.conf && grep -qx USER=thuman /etc/claude-sudo-window.conf'
out=$(run); rc=$?
check "7b second run is harmless (same conf)" '[ $rc -eq 0 ] && [ "$(grep -c . /etc/claude-sudo-window.conf)" = 3 ]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
