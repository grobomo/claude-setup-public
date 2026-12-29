#!/bin/sh
# Tests that summarize-sudo-log.sh groups grep records by parent
# program and argv length (#4069). Fixture log, no root, temp dir.
set -u
[ "$(id -u)" != 0 ] || { echo "FATAL: run as a normal user"; exit 1; }
S=$(cd "$(dirname "$0")/.." && pwd)/modules/system/maintenance/summarize-sudo-log.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export ROOT="$T/root"
mkdir -p "$ROOT/var/log"
F=$ROOT/var/log/claude-disk/sudo-log-summary.txt
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; sed 's/^/      /' "$F" 2>/dev/null; fail=$((fail+1)); fi; }
TOK=ghp_SECRETTOKEN999
{
  # 3 short greps after /usr/bin/bash, 2 huge greps after /usr/bin/git
  i=0; while [ $i -lt 3 ]; do
    echo 'Dec 29 10:00:00 : claude2 : TTY=unknown ; PWD=/ ; USER=root ; COMMAND=/usr/bin/bash -c x'
    echo 'Dec 29 10:00:01 : claude2 : TTY=unknown ; PWD=/ ; USER=root ; COMMAND=/usr/bin/grep -q a b'
    i=$((i+1)); done
  i=0; while [ $i -lt 2 ]; do
    echo 'Dec 29 10:01:00 : claude2 : TTY=unknown ; PWD=/ ; USER=root ; COMMAND=/usr/bin/git ls-files'
    printf 'Dec 29 10:01:01 : claude2 : TTY=unknown ; PWD=/ ; USER=root ; COMMAND=/usr/bin/grep -l %s' "$TOK"
    j=0; while [ $j -lt 1500 ]; do printf ' wiki/f%04d.md' $j; j=$((j+1)); done; echo
    i=$((i+1)); done
} > "$ROOT/var/log/sudo.log"
out=$(sh "$S" "$(id -gn)" 2>&1); rc=$?
check "runs ok (rc $rc: $out)" '[ $rc = 0 ] && [ -f "$F" ]'
check "grep heading present" 'grep -q "^parent program x argv chars band" "$F"'
check "huge greps: parent git, band 10000+" 'grep -Eq "^[0-9]+ 2 /usr/bin/git 10000\+$" "$F"'
check "short greps: parent bash, band <100" 'grep -Eq "^[0-9]+ 3 /usr/bin/bash <100$" "$F"'
check "no argument value in output" '! grep -q "$TOK" "$F" && ! grep -q "wiki/f0001" "$F"'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
