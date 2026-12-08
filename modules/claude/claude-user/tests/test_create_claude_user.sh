#!/bin/sh
# Tests create-claude-user.sh. Run as root in a THROWAWAY container
# (CI: almalinux:10, debian:12). It creates and changes accounts.
# shellcheck disable=SC2016,SC2034
S=$(cd "$(dirname "$0")/.." && pwd)/create-claude-user.sh
if [ "$(id -u)" != 0 ] || { [ ! -f /.dockerenv ] && [ ! -f /run/.containerenv ]; }; then
  echo "run as root in a container"; exit 2
fi
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
useradd -m -U -s /bin/sh boss; chmod 700 /home/boss
out=$(sh "$S" boss 2>&1); rc=$?
check "1 creates claude: exit 0, OK box" '[ $rc -eq 0 ] && id claude >/dev/null && echo "$out" | grep -q "OK: claude"'
check "2 home 700, password locked" '[ "$(stat -c %a /home/claude)" = 700 ] && passwd -S claude | grep -qE "^claude (L|LK) "'
check "3 not in wheel/sudo" '! id -nG claude | grep -qwE "wheel|sudo"'
check "4 cannot read the 700 admin home" 'echo "$out" | grep -q "can read /home/boss: no"'
out=$(sh "$S" boss 2>&1); rc=$?
check "5 second run: checks only, exit 0" '[ $rc -eq 0 ] && echo "$out" | grep -q "exists: checking only"'
G=wheel; getent group wheel >/dev/null || G=sudo
usermod -aG "$G" claude; out=$(sh "$S" boss 2>&1); rc=$?
check "6 claude in $G: refused" '[ $rc -eq 1 ] && echo "$out" | grep -q "in group $G"'
gpasswd -d claude "$G" >/dev/null
mkdir -p /etc/sudoers.d; echo "claude ALL=(ALL) ALL" > /etc/sudoers.d/x
out=$(sh "$S" boss 2>&1); rc=$?
check "7 sudo rule for claude: refused" '[ $rc -eq 1 ] && echo "$out" | grep -q "sudo rule"'
rm /etc/sudoers.d/x; chmod 777 /home/boss; out=$(sh "$S" boss 2>&1); rc=$?
check "8 admin home 777: refused" '[ $rc -eq 1 ] && echo "$out" | grep -q "writable by"'
chmod 700 /home/boss; out=$(sh "$S" nobody_here 2>&1); rc=$?
check "9 unknown admin: refused" '[ $rc -eq 1 ]'
out=$(sh "$S" 2>&1); rc=$?
check "10 no args: usage, exit 2" '[ $rc -eq 2 ]'
out=$(sh "$S" boss 'Bad;name' 2>&1); rc=$?
check "11 bad name: exit 2" '[ $rc -eq 2 ]'
out=$(sh "$S" boss 2>&1); w=$(echo "$out" | awk 'length>38' | wc -l)
check "12 output fits 38 columns" '[ "$w" -eq 0 ]'
mkdir -p /tmp/nb; for t in useradd usermod passwd stat getent id cut tr grep chmod; do ln -sf "$(command -v $t)" /tmp/nb/$t; done
out=$(PATH=/tmp/nb /bin/sh "$S" boss 2>&1); rc=$?
check "13 no runuser/su: refuses (exit 2), no false OK" '[ $rc -eq 2 ] && ! echo "$out" | grep -q "OK:"'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
