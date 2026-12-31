#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #2091: tests for tools/build-decision-backpointers.py (fake tree).
D=$(cd "$(dirname "$0")/.." && pwd)
P=${PROG:-$D/tools/build-decision-backpointers.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
mkdir -p "$T/wiki/decisions"
M=$T/wiki/decisions
printf '# 0001: A\n\nStatus: accepted.\n' > "$M/0001-a.md"
printf '# 0002: B\n\nStatus: accepted. Supersedes 0001.\n' > "$M/0002-b.md"
printf '# 0003: C\n\nStatus: accepted. Changes only the cap from 0002; rest stands.\n' > "$M/0003-c.md"
printf '# 0004: D\n\nStatus: accepted. Supersedes nothing. Builds on 0001.\n' > "$M/0004-d.md"
python3 -I "$P" "$T" || no "build runs"
F=$M/superseded-by.md
grep -q '^- 0001 -> changed by 0002$' "$F" && ok "A -> B" || no "A -> B"
grep -q '^- 0002 -> changed by 0003$' "$F" && ok "B -> C" || no "B -> C"
[ "$(grep -c '^- ' "$F")" = 2 ] && ok "no other lines" || no "no other lines"
python3 -I "$P" --check "$T" && ok "fresh passes" || no "fresh passes"
printf '\nSupersedes 0001 too.\n' >> "$M/0004-d.md"
printf '# 0005: E\n\nStatus: accepted. Supersedes 0001.\n' > "$M/0005-e.md"
python3 -I "$P" --check "$T" >/dev/null && no "stale fails" || ok "stale fails"
python3 -I "$P" "$T"
[ "$(python3 -I "$P" --of 0001 "$T")" = "0002, 0004, 0005" ] && ok "--of" || no "--of"
python3 -I "$P" --check "$D" && ok "real tree fresh" || no "real tree fresh"
exit $fail
