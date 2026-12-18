#!/bin/bash
# #1288: tests for tools/list-wiki-review-pages.py (throwaway repo).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
L() { python3 -I "$D/tools/list-wiki-review-pages.py" --root "$T" "$@"; }
cd "$T" && git init -q && git config user.email a@b.c && git config user.name t
mkdir wiki
printf '# old\n' > wiki/old.md
git add . && GIT_COMMITTER_DATE=2020-01-01T00:00:00 git commit -q -m old --date=2020-01-01T00:00:00
printf '# new\nhost 10.1.2.3 and 203.0.113.5\n' > wiki/new.md
git add . && git commit -q -m new
out=$(L --since 2024-01-01)
echo "$out" | grep -qx 'wiki/new.md' && ok "changed page listed" || no "changed page listed"
echo "$out" | grep -qx 'wiki/old.md' && no "old page skipped" || ok "old page skipped"
echo "$out" | grep -q 'SECRET wiki/new.md:2: ip' && ok "real ip flagged" || no "real ip flagged"
[ "$(echo "$out" | grep -c '^SECRET')" = 1 ] && ok "doc ip not flagged" || no "doc ip not flagged"
echo "$out" | grep -q 'CHECKLIST' && ok "checklist printed" || no "checklist printed"
L --all | grep -qx 'wiki/old.md' && ok "--all lists old page" || no "--all lists old page"
printf 'tok ghp_%s\n' aaaaaaaaaaaaaaaaaaaaaaaa > wiki/t.md
L --all | grep -q 'SECRET wiki/t.md:1: token' && ok "token flagged" || no "token flagged"
L --bogus >/dev/null; [ $? -eq 2 ] && ok "bad flag exits 2" || no "bad flag exits 2"
exit $fail
