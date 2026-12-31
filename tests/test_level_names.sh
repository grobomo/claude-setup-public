#!/bin/sh
# #267: levels are numbered by model size. L1 receptionist
# (Haiku), L2 support agent (Sonnet), L3 workers, L4 manager.
# Before #267 "L1" meant the support agent; fail on that old
# meaning outside history (plan wiki/plans/level-rename.md).
set -u
R="${REPO_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$R" || exit 1
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
no() { echo "FAIL  $1"; echo "$2"; fail=$((fail+1)); }
# History keeps old words (like #227); glossary maps them.
# wiki/topics is generated and gitignored (build-wiki-topics) and quotes decision titles; skip it (#4368)
HIST='^wiki/(decisions|plans|rca|reviews|topics)/'
HIST="$HIST|^wiki/lessons(-archive)?\.md:"
HIST="$HIST|^wiki/glossary\.md:|^tests/test_level_names\.sh:"
# Index lines that point old names to new ones.
IDX='^wiki/(README|INDEX)\.md:[0-9]+:(.*L1 = now L2|Levels: )'
# Not the old meaning: ids (L1=, $L1, L1_X, l1-x), test IDs
# (check or chk "L1 ...", ok L1, heredoc L1), CIS L1, receptionist,
# and old-marker readers tagged #267.
NOTOLD='L1 secretary|CIS (Server )?L1|receptionist|\[L1\] [Bb]rief.*#267'
NOTOLD="$NOTOLD|(check|chk|ok|t) \"?L1 |<<'L1'|:L1\$"
# #429: the old scheme had no L4 (plans/level-rename.md), so a
# line that also names L4 (BOARD_AS L1..L4) is the new scheme.
NOTOLD="$NOTOLD|(^|[^[:alnum:]_])L4([^[:alnum:]_]|\$)"
# Strip identifiers first, then look for a bare word L1.
bad=$(grep -rIn -w L1 modules tools tests wiki .github |
  grep -vE "$HIST" | grep -vE "$IDX" | grep -vE "$NOTOLD" |
  sed -E 's/[$\{]L1|L1[=_-]//g' | grep -w L1)
if [ -z "$bad" ]; then ok "no old 'L1' (support agent) outside history"
else no "old level name (#267), say L2:" "$bad"; fi
# The card's own examples, anywhere outside history.
pat='L1 *= *Sonnet|L1 \((support agent|quarantined Sonnet)\)'
pat="$pat|L1 support|\"\\[L1\\] Brief: \" \\+"
bad=$(grep -rInE "$pat" modules tools tests wiki .github |
  grep -vE "$HIST" | grep -vE "$IDX")
if [ -z "$bad" ]; then ok "no 'L1 = Sonnet' style wording"
else no "stale wording (#267):" "$bad"; fi
# Writers use the new marker; readers still accept the old.
if grep -q '"Brief: " + brief' \
  modules/l1-support/triage-issue-with-l1 &&
  grep -q '^TAG_DISPATCH = "L2 dispatch"' \
  modules/l1-support/triage-issue-with-l1 &&
  grep -q '^BRIEF = MARK + " \[L2\] Brief:"' tools/route-start
then ok "new comments say [L2] Brief"
else no "writer or reader lacks [L2] Brief" ""; fi
G=wiki/glossary.md
miss=""
for l in '- L1 = receptionist (Haiku)' \
  '- L2 = support agent (Sonnet)' '- L3 = workers' \
  '- L4 = manager' '- L1 (support agent) -> L2'; do
  grep -qF -- "$l" "$G" 2>/dev/null || miss="$miss
$l"
done
if [ -z "$miss" ]; then ok "glossary maps old -> new levels"
else no "glossary lacks:" "$miss"; fi
if grep -q '(glossary.md)' wiki/README.md
then ok "index links the glossary"
else no "index lacks the glossary" ""; fi
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
