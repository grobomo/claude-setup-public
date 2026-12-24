#!/bin/bash
# Tests for tools/check-wiki-links.py on a throwaway wiki.
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd); C=${1:-$ROOT/tools/check-wiki-links.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
W=$T/w; mkdir -p "$W/plans"
printf -- '- [A](plans/a.md)\n- [web](https://example.com/x)\n' > "$W/README.md"
printf 'See [index](../README.md#top) and [self](#x).\n' > "$W/plans/a.md"
out=$(python3 -I "$C" "$W"); rc=$?
check "1 clean wiki: exit 0" '[ $rc -eq 0 ] && [[ "$out" == *"0 finding"* ]]'
echo "orphan" > "$W/plans/b.md"
out=$(python3 -I "$C" "$W"); rc=$?
check "2 page not in the index: found, exit 1" '[ $rc -eq 1 ] && [[ "$out" == *"not in the index: plans/b.md"* ]]'
printf -- '- [B](plans/b.md)\n' >> "$W/README.md"; echo "[gone](../decisions/0001-x.md)" >> "$W/plans/b.md"
out=$(python3 -I "$C" "$W"); rc=$?
check "3 broken relative link: found, exit 1" '[ $rc -eq 1 ] && [[ "$out" == *"broken link in plans/b.md: ../decisions/0001-x.md"* ]]'
check "4 web links and anchors are not checked" '[[ "$out" != *"example.com"* && "$out" != *"#x"* ]]'
# Files outside the wiki (top README, module READMEs): links checked too
# (a stale README link slipped through on 2026-12-07); no index rule there.
sed -i '$d' "$W/plans/b.md"; mkdir -p "$T/mod/x"
printf 'Start: [howto](w/plans/a.md)\n' > "$T/README.md"; printf '[up](../../README.md)\n' > "$T/mod/x/README.md"
out=$(python3 -I "$C" "$W"); rc=$?
check "5 outside the wiki, good links: clean" '[ $rc -eq 0 ]'
printf '[old](w/howto/two-repos.md)\n' >> "$T/README.md"
out=$(python3 -I "$C" "$W"); rc=$?
check "6 broken link in a README outside the wiki: found" '[ $rc -eq 1 ] && [[ "$out" == *"broken link in ../README.md: w/howto/two-repos.md"* ]]'
# Git-ignored files (a stale generated wiki/INDEX.md) are skipped
# inside a git tree; the same file tracked is checked (#2667).
sed -i '$d' "$T/README.md"
git -C "$T" init -q; printf 'w/INDEX.md\n' > "$T/.gitignore"
printf -- '- [x](gone.md)\n' > "$W/INDEX.md"
out=$(python3 -I "$C" "$W"); rc=$?
check "7 ignored wiki/INDEX.md with a broken link: no finding" '[ $rc -eq 0 ] && [[ "$out" != *INDEX.md* ]]'
: > "$T/.gitignore"; git -C "$T" add w/INDEX.md
out=$(python3 -I "$C" "$W"); rc=$?
check "8 same file tracked: finding" '[ $rc -eq 1 ] && [[ "$out" == *"broken link in INDEX.md: gone.md"* ]]'
# Same rule for a .md outside the wiki (the repo walk), e.g. an
# ignored module README (#2670).
git -C "$T" rm -q --cached w/INDEX.md; rm "$W/INDEX.md"
mkdir -p "$T/m"; printf '[x](gone.md)\n' > "$T/m/README.md"
printf 'm/README.md\n' > "$T/.gitignore"
out=$(python3 -I "$C" "$W"); rc=$?
check "9 ignored m/README.md outside the wiki: no finding" '[ $rc -eq 0 ] && [[ "$out" != *m/README.md* ]]'
: > "$T/.gitignore"; git -C "$T" add m/README.md
out=$(python3 -I "$C" "$W"); rc=$?
check "10 same file tracked: finding" '[ $rc -eq 1 ] && [[ "$out" == *"broken link in ../m/README.md: gone.md"* ]]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
