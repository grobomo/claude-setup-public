#!/bin/bash
# Tests tools/queue_order.py (#542): rank, sort key, check, load, save.
# M=path overrides the module (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
M=${M:-"$D/tools/queue_order.py"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if [ "$2" = "$3" ]; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1: got [$2] want [$3]"; F=$((F+1)); fi; }
py() { python3 -I -c 'import importlib.util,sys,json
s=importlib.util.spec_from_file_location("q",sys.argv[1]); q=importlib.util.module_from_spec(s); s.loader.exec_module(q)
exec(sys.argv[2])' "$M" "$1" 2>&1; }

chk "O1 listed cards rank by position" "$(py 'print(q.rank([7,3,9]))')" "{7: 0, 3: 1, 9: 2}"
chk "O2 unlisted card ranks after all listed" "$(py 'r=q.rank([7,3]); print(q.sort_key(r,3), q.sort_key(r,99))')" "1 2"
chk "O3 sorting by the key puts the listed order first, then the rest by number" \
  "$(py 'r=q.rank([9,4]); print(sorted([1,4,9,2], key=lambda n:(q.sort_key(r,n),n)))')" "[9, 4, 1, 2]"
chk "O4 good order accepted" "$(py 'print(repr(q.check([3,1,2],[1,2,3,4])))')" "''"
chk "O5 a non-Queued card is refused" "$(py 'print(q.check([3,8],[1,2,3]))')" "not in Queued: #8"
chk "O6 same card twice refused" "$(py 'print(q.check([3,3],[3]))')" "a card is listed twice"
chk "O7 bool, text, zero, negative refused" "$(py 'print([bool(q.check(x,[1])) for x in ([True],["1"],[0],[-1],[1.0])])')" "[True, True, True, True, True]"
chk "O8 empty, non-list and too long refused" "$(py 'print([bool(q.check(x,list(range(1,900)))) for x in ([],"x",None,list(range(1,600)))])')" "[True, True, True, True]"
chk "O9 save then load round-trips; no temp file left" "$(py "q.save('$T/s',[5,2,8]); print(q.load('$T/s'), sorted(__import__('os').listdir('$T/s')))")" "[5, 2, 8] ['queue-order.json']"
chk "O10 missing file loads as []" "$(py "print(q.load('$T/none'))")" "[]"
echo 'oops' > "$T/s/queue-order.json"
chk "O11 unreadable file loads as []" "$(py "print(q.load('$T/s'))")" "[]"
echo '{"a":1}' > "$T/s/queue-order.json"
chk "O12 wrong JSON type loads as []" "$(py "print(q.load('$T/s'))")" "[]"
echo '[4,"x",true,-2,6]' > "$T/s/queue-order.json"
chk "O13 bad entries dropped on load" "$(py "print(q.load('$T/s'))")" "[4, 6]"
echo "---"; echo "passed $P, failed $F"
[ "$F" = 0 ]
