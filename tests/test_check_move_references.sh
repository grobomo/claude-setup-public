#!/bin/bash
# Tests for tools/check-move-references (#3973): a fixture git repo
# with one move; references fixed -> ok; one missed reference in a
# test, a unit file and a wiki link -> FAIL with file:line; frozen
# records refused; pinned gsu-file paths left out; archive index.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
C=${CHECK:-$D/tools/check-move-references}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

R=$T/repo
mkdir -p "$R"/tools/old "$R"/tests "$R"/units "$R"/wiki/plans \
  "$R"/wiki/howto "$R"/wiki/queue
cd "$R" || exit 1
git init -q .
echo 'echo hi' >tools/old/sync-x
echo 'bash tools/new/sync-x' >tests/test_x.sh
echo 'ExecStart=%h/r/tools/new/sync-x' >units/x.service
echo 'See [x](../../tools/new/sync-x).' >wiki/howto/x.md
echo 'not tools/old/sync-xy, my-tools/old/sync-x' >wiki/plans/p.md
git add -A
mkdir -p tools/new
git mv tools/old/sync-x tools/new/sync-x
echo 'tools/old/sync-x tools/new/sync-x' >"$T/plan"

out=$("$C" "$T/plan" "$R"); rc=$?
t "all references updated: exit 0" '[ $rc = 0 ]'
t "summary says ok" 'echo "$out" | grep -q "0 reference(s) left, ok"'

# One missed reference in each kind the card names.
echo 'bash tools/old/sync-x' >>tests/test_x.sh
echo 'ExecStart=%h/r/tools/old/sync-x' >>units/x.service
echo 'Old: [x](../../tools/old/sync-x).' >>wiki/howto/x.md
out=$("$C" "$T/plan" "$R"); rc=$?
t "missed references: exit 1" '[ $rc = 1 ]'
t "names the test file:line" \
  'echo "$out" | grep -qx "tests/test_x.sh:2: tests: tools/old/sync-x"'
t "names the unit file:line" \
  'echo "$out" | grep -qx "units/x.service:2: units: tools/old/sync-x"'
t "names the wiki link file:line" \
  'echo "$out" | grep -qx "wiki/howto/x.md:2: docs: tools/old/sync-x"'
t "longer names are not hits" '! echo "$out" | grep -q "plans/p.md"'
git checkout -q -- tests units wiki

# Wiki-relative link: wiki/plans/a.md linked as ../plans/a.md.
echo a >wiki/plans/a.md
echo 'Read [a](../plans/a.md).' >wiki/howto/y.md
echo 'wiki/plans/a.md wiki/archive/a.md' >"$T/wplan"
"$C" "$T/wplan" "$R" >"$T/w.out"; rc=$?
t "wiki-relative link found" \
  '[ $rc = 1 ] && grep -qx "wiki/howto/y.md:1: docs: wiki/plans/a.md" "$T/w.out"'

# Frozen records are refused.
for p in wiki/decisions/0001-a.md wiki/lessons/12-x.md wiki/lessons.md \
    wiki/decisions wiki/lessons/ wiki wiki/; do
  echo "$p wiki/old/x.md" >"$T/fplan"
  "$C" "$T/fplan" "$R" >/dev/null 2>"$T/f.err"; rc=$?
  t "refuses $p" '[ $rc = 2 ] && grep -q refused "$T/f.err"'
done

# Pinned root file (gsu-file in wiki/queue/*.steps): left out.
echo 'gsu-file tools/old/pinned /opt/x/pinned abc' >wiki/queue/9.steps
echo 'tools/old/pinned tools/new/pinned' >"$T/pplan"
out=$("$C" "$T/pplan" "$R"); rc=$?
t "pinned path left out" \
  '[ $rc = 1 ] && echo "$out" | grep -q "leave out: tools/old/pinned: pinned in wiki/queue/9.steps"'
rm wiki/queue/9.steps

# Archive move needs an index line; the index itself is not a hit.
echo 'wiki/plans/a.md archive/wiki/plans/a.md' >"$T/aplan"
rm wiki/howto/y.md
out=$("$C" "$T/aplan" "$R"); rc=$?
t "archive without index line fails" \
  '[ $rc = 1 ] && echo "$out" | grep -q "no index line: wiki/plans/a.md"'
mkdir -p archive
echo '- wiki/plans/a.md: done plan, last change 2026-12-01' >archive/INDEX.md
out=$("$C" "$T/aplan" "$R"); rc=$?
t "archive with index line passes" '[ $rc = 0 ]'

# Usage errors.
echo 'only-one' >"$T/bad"
"$C" "$T/bad" "$R" >/dev/null 2>&1; rc=$?
t "bad plan line: exit 2" '[ $rc = 2 ]'
echo '/etc/x y' >"$T/bad"
"$C" "$T/bad" "$R" >/dev/null 2>&1; rc=$?
t "absolute path: exit 2" '[ $rc = 2 ]'

exit $fail
