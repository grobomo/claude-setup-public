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
py() { python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); from board_repo import *; print(eval(sys.argv[2]))' "$D/tools" "$1"; }
t "M1 full_ref unchanged with manager" "$(REPO=o/b MANAGER_REPO=o/m py 'full_ref(7)')" "o/b#7"
t "M2 manager_full_ref" "$(REPO=o/b MANAGER_REPO=o/m py 'manager_full_ref("#7")')" "o/m#7"
t "M3 unset: worker repo" "$(REPO=o/b py 'manager_full_ref(7)')" "o/b#7"
printf 'REPO=o/b\nMANAGER_REPO=o/m\n' > "$T/m.env"
t "M4 board.env MANAGER_REPO" "$(REPO='' BOARD_CONFIG=$T/m.env py 'manager_full_ref(7)')" "o/m#7"
t "M5 is_manager_repo yes" "$(REPO=o/b MANAGER_REPO=o/m py 'is_manager_repo("o/m#3")')" "True"
t "M6 is_manager_repo worker" "$(REPO=o/b MANAGER_REPO=o/m py 'is_manager_repo("o/b#3")')" "False"
t "M7 unset: never manager" "$(REPO=o/b py 'is_manager_repo("o/b#3")')" "False"
t "M8 both repos: refused" "$(REPO=o/b MANAGER_REPO=o/m py 'resolve_bare(5, lambda r,n: True)')" ""
t "M9 only manager" "$(REPO=o/b MANAGER_REPO=o/m py 'resolve_bare(5, lambda r,n: r=="o/m")')" "o/m#5"
t "M10 only worker" "$(REPO=o/b MANAGER_REPO=o/m py 'resolve_bare(5, lambda r,n: r=="o/b")')" "o/b#5"
t "M11 unset: no lookup" "$(REPO=o/b py 'resolve_bare(5, None)')" "o/b#5"
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
