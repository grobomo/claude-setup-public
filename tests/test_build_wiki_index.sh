#!/bin/bash
# #1428: tests for tools/build-wiki-index.py (throwaway tree).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
B() { python3 -I "$D/tools/build-wiki-index.py" "$@"; }
mkdir -p "$T/wiki/howto" "$T/wiki/plans"
printf '# A\n<!-- Index: Do A || short note -->\n' > "$T/wiki/howto/a.md"
printf '# B\nTopics: x\n<!-- Index: Do B -->\n' > "$T/wiki/plans/b.md"
printf '# no entry\n' > "$T/wiki/howto/c.md"
B "$T" && ok "build runs" || no "build runs"
grep -q '^- \[Do A\](howto/a.md) -- short note$' "$T/wiki/INDEX.md" && ok "entry with note" || no "entry with note"
grep -q '^- \[Do B\](plans/b.md)$' "$T/wiki/INDEX.md" && ok "entry without note" || no "entry without note"
grep -q 'c.md' "$T/wiki/INDEX.md" && no "page without entry skipped" || ok "page without entry skipped"
B --check "$T" >/dev/null && ok "check passes" || no "check passes"
printf '# D\n<!-- Index: Bad ] title -->\n' > "$T/wiki/howto/d.md"
out=$(B --check "$T"); rc=$?
[ $rc -ne 0 ] && echo "$out" | grep -q 'howto/d.md' && ok "bad line fails check" || no "bad line fails check"
B --check "$D" >/dev/null && ok "real tree passes" || no "real tree passes"
git -C "$D" check-ignore -q wiki/INDEX.md && ok "INDEX.md ignored" || no "INDEX.md ignored"
exit $fail
