#!/bin/bash
# #1255: tests for tools/build-wiki-topics.py (throwaway tree).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
B() { python3 -I "$D/tools/build-wiki-topics.py" "$@"; }
mkdir -p "$T/wiki/lessons" "$T/wiki/decisions"
printf '# Lesson: quote paths (#5)\n' > "$T/wiki/lessons/5-quote.md"
printf '# 0001 Use ssh keys\n' > "$T/wiki/decisions/0001-keys.md"
printf '# map\nlessons/5-quote: shell\ndecisions/0001-keys: security shell\n' > "$T/wiki/topics.map"
B "$T" >/dev/null && ok "build runs" || no "build runs"
grep -q 'quote paths' "$T/wiki/topics/shell.md" && grep -q '0001-keys' "$T/wiki/topics/shell.md" && ok "page lists both" || no "page lists both"
grep -q '(shell.md)' "$T/wiki/topics/README.md" && ok "index lists topic" || no "index lists topic"
B --check "$T" >/dev/null && ok "check passes" || no "check passes"
printf '# Lesson: new (#6)\n' > "$T/wiki/lessons/6-new.md"
out=$(B --check "$T"); rc=$?
[ $rc -ne 0 ] && echo "$out" | grep -q 'no topic: lessons/6-new' && ok "untopiced lesson fails" || no "untopiced lesson fails"
echo 'lessons/6-new: shell' >> "$T/wiki/topics.map"
B --check "$T" >/dev/null && no "stale page fails" || ok "stale page fails"
B "$T" >/dev/null; B --check "$T" >/dev/null && ok "rebuilt passes" || no "rebuilt passes"
echo 'lessons/9-gone: shell' >> "$T/wiki/topics.map"
B --check "$T" | grep -q 'missing file' && ok "missing file fails" || no "missing file fails"
B --check "$D" >/dev/null && ok "real tree passes" || no "real tree passes"
exit $fail
