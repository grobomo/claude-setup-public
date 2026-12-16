#!/bin/bash
# #768: tools/board_repo.py full_ref(): OWNER/NAME#N for
# `secretary say`, or "" (caller skips) -- never a bare #N.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if [ "$2" = "$3" ]; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; echo "     got: '$2' want: '$3'"; fail=$((fail+1)); fi; }
fr() { python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); from board_repo import full_ref; print(full_ref(sys.argv[2]))' "$D/tools" "$1"; }
export BOARD_CONFIG=$T/none
t "B1 env REPO + 7" "$(REPO=o/b fr 7)" "o/b#7"
t "B2 env REPO + #7" "$(REPO=o/b fr '#7')" "o/b#7"
t "B3 no repo: empty" "$(REPO='' fr 7)" ""
printf 'X=1\nREPO="o/c"\n' > "$T/b.env"
t "B4 board.env REPO=" "$(REPO='' BOARD_CONFIG=$T/b.env fr 7)" "o/c#7"
t "B5 env wins over board.env" "$(REPO=o/b BOARD_CONFIG=$T/b.env fr 7)" "o/b#7"
t "B6 bad repo: empty" "$(REPO='o b' fr 7)" ""
t "B7 repo without owner: empty" "$(REPO=oc fr 7)" ""
t "B8 bad number: empty" "$(REPO=o/b fr '#7x')" ""
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
