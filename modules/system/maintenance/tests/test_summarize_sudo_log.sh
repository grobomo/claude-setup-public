#!/bin/sh
# Tests summarize-sudo-log.sh (#2740): a fixture sudo.log with
# wrapped records (4 space indent) and a rotated .gz gives the right
# counts, and no COMMAND argument reaches the output. Safe anywhere:
# no root, writes only in a temp dir.
# shellcheck disable=SC2016
set -u
[ "$(id -u)" != 0 ] || { echo "FATAL: run as a normal user"; exit 1; }
S=$(cd "$(dirname "$0")/.." && pwd)/summarize-sudo-log.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export ROOT="$T/root"
mkdir -p "$ROOT/var/log"
pass=0; fail=0
F=$ROOT/var/log/claude-disk/sudo-log-summary.txt
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; sed 's/^/      /' "$F" 2>/dev/null; fail=$((fail+1)); fi; }
TOK=ghp_SECRETTOKEN123
# Old rotated copies: the newest .gz is read, the older one not.
printf 'Dec 24 08:00:00 : claude2 : TTY=unknown ; PWD=/ ; USER=root ;\n    COMMAND=/usr/bin/oldest\n' | gzip > "$ROOT/var/log/sudo.log-1.gz"
touch -d '2 days ago' "$ROOT/var/log/sudo.log-1.gz"
printf 'Dec 24 09:10:00 : claude2 : TTY=unknown ; PWD=/ ; USER=claude ;\n    COMMAND=/usr/bin/gh api\n' | gzip > "$ROOT/var/log/sudo.log-2.gz"
# Line lengths: rec1 66+1 + 26+1 = 94; rec2 54+1; rec3 two cont.
{
  printf 'Dec 24 10:00:01 : claude2 : TTY=unknown ; PWD=/home/x ; USER=root ;\n'
  printf '    COMMAND=/usr/bin/git push\n'
  printf 'Dec 24 10:05:00 : claude3 : TTY=unknown ; PWD=/ ; USER=root ; COMMAND=/usr/bin/git status\n'
  printf 'Dec 24 11:00:00 : claude2 : TTY=unknown ; PWD=/ ; USER=claude ;\n'
  printf '    COMMAND=/usr/bin/curl -H Authorization: token %s\n' "$TOK"
  printf '    --data x=%s https://example.invalid/\n' "$TOK"
} > "$ROOT/var/log/sudo.log"
G=$(id -gn)
out=$(sh "$S" "$G" 2>&1); rc=$?
check "runs ok and writes the file (rc $rc: $out)" '[ $rc = 0 ] && [ -f "$F" ]'
check "4 records, 4 joined lines (one in the .gz)" 'grep -qx "records 4, bytes [0-9]*, joined lines 4" "$F"'
check "newest .gz read" 'grep -q "^Dec 24 09 claude 1 " "$F"'
check "older .gz not read" '! grep -q oldest "$F"'
check "hour 10 root: 2 records" 'grep -q "^Dec 24 10 root 2 " "$F"'
check "hour 11 claude: 1 record" 'grep -q "^Dec 24 11 claude 1 " "$F"'
check "git counted twice by records" 'sed -n "/by records/,/by bytes/p" "$F" | grep -q "^2 [0-9]* /usr/bin/git$"'
check "curl is top by bytes" 'sed -n "/by bytes/,/longest/p" "$F" | sed -n 2p | grep -q " /usr/bin/curl$"'
check "longest record is the wrapped curl one" 'tail -n 1 "$F" | grep -q "Dec 24 11 claude /usr/bin/curl$"'
check "no token in output" '! grep -q "$TOK" "$F"'
check "no arguments in output" '! grep -qE "push|status|Authorization|--data|example" "$F"'
check "under 200 lines" '[ "$(wc -l < "$F")" -lt 200 ]'
check "file mode 640" '[ "$(stat -c %a "$F")" = 640 ]'
# A bad group is refused.
check "bad group refused" '! sh "$S" "Bad;grp" >/dev/null 2>&1'
echo "passed $pass failed $fail"
[ "$fail" = 0 ]
