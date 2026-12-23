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
printf '# map\nlessons/5-quote: shell testing\ndecisions/0001-keys: security shell\n' > "$T/wiki/topics.map"
B "$T" >/dev/null && ok "build runs" || no "build runs"
grep -q 'quote paths' "$T/wiki/topics/shell.md" && grep -q '0001-keys' "$T/wiki/topics/shell.md" && ok "page lists both" || no "page lists both"
grep -q '(shell.md)' "$T/wiki/topics/README.md" && ok "index lists topic" || no "index lists topic"
B --check "$T" >/dev/null && ok "check passes" || no "check passes"
printf '# Lesson: new (#6)\n' > "$T/wiki/lessons/6-new.md"
out=$(B --check "$T"); rc=$?
[ $rc -ne 0 ] && echo "$out" | grep -q 'no topic: lessons/6-new' && ok "untopiced lesson fails" || no "untopiced lesson fails"
out=$(B --check "$T"); echo "$out" | grep -q "add a line 'Topics:" && ok "message says add Topics:" || no "message says add Topics:"
printf '# Lesson: new (#6)\n\nTopics: shell testing\n' > "$T/wiki/lessons/6-new.md"
B --check "$T" >/dev/null && ok "Topics: line, no map line passes" || no "Topics: line, no map line passes"
printf '# Lesson: new (#6)\n\nTopics: shell tests\n' > "$T/wiki/lessons/6-new.md"
out=$(B --check "$T"); rc=$?
[ $rc -ne 0 ] && echo "$out" | grep -q 'unknown topic tests in lessons/6-new.md' && ok "unknown topic name fails" || no "unknown topic name fails"
echo 'tests' > "$T/wiki/topics.legacy"
B --check "$T" >/dev/null && ok "name in topics.legacy passes" || no "name in topics.legacy passes"
rm "$T/wiki/topics.legacy"
printf '# Lesson: new (#6)\n\nTopics: shell testing\n' > "$T/wiki/lessons/6-new.md"
B "$T" >/dev/null; grep -q 'new' "$T/wiki/topics/testing.md" && ok "own topic builds page" || no "own topic builds page"
echo 'lessons/6-new: security' >> "$T/wiki/topics.map"
B "$T" >/dev/null; [ ! -e "$T/wiki/topics/security.md" ] || grep -q 'new' "$T/wiki/topics/security.md" && no "file line wins over map" || ok "file line wins over map"
out=$(B --check "$T"); echo "$out" | grep -q 'topics.map line .*lessons/6-new has a Topics: line' && ok "map line duplicating Topics: fails" || no "map line duplicating Topics: fails"
sed -i '$d' "$T/wiki/topics.map"
B --check "$T" >/dev/null && ok "old-only map lines pass" || no "old-only map lines pass"
B --check "$D" >/dev/null && ok "real tree passes" || no "real tree passes"
exit $fail
