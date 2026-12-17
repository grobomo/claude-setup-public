#!/bin/bash
# #1159: tests for tools/find-relevant-notes (fixture wiki in a temp git repo)
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
R=$T/repo; export CLAUDE_SETUP_STATE=$T/state
mkdir -p "$R/wiki/lessons" "$R/wiki/decisions"
L=$R/wiki/lessons; X=$R/wiki/decisions
w() { printf '%s\n' "$2" > "$1"; }
w $L/1-kiwi.md "# Lesson: kiwi bananas ripen quickly (#1)

Kiwi and bananas ripen quickly in the warm cellar. Second line."
w $L/2-quartz.md "# Lesson: quartz crystal oscillator drift (#2)

The quartz oscillator drifts with crystal temperature. Use tools/clock-sync."
w $L/3-mango.md "# Lesson: mango smoothie blender noise (#3)

Mango smoothie blender noise rises with frozen fruit."
w $L/4-plain.md "# Lesson: plain things (#4)

Nothing special here at all."
w $X/0001-old-cache.md "# 0001: cache pelican storage

Status: superseded by [0002](0002-new-cache.md)

Pelican cache storage in memory."
w $X/0002-new-cache.md "# 0002: cache pelican storage on disk

Status: accepted

Pelican cache storage on disk is better."
w $X/0003-nostatus.md "# 0003: walrus ledger rotation

Walrus ledger rotation happens weekly."
for i in 5 6 7 8 9; do w $L/$i-f.md "# Lesson: filler $i (#$i)

Filler text number $i about nothing."; done
git -C "$R" init -q && git -C "$R" add -A &&
  git -C "$R" -c user.name=t -c user.email=t@t commit -qm init
f() { python3 -I "$D/tools/find-relevant-notes" --repo "$R" "$@"; }

out=$(f "quartz crystal oscillator drift"); rc=$?
[ $rc -eq 0 ] && [ "$(echo "$out" | head -1 | cut -d' ' -f1-2)" = "lesson wiki/lessons/2-quartz.md" ] \
  && ok "best lesson first" || no "best lesson first: $out"
echo "$out" | sed -n 2,3p | grep -q 'quartz crystal oscillator drift (#2)' \
  && echo "$out" | sed -n 3p | grep -qx '  The quartz oscillator drifts with crystal temperature.' \
  && ok "title and first sentence" || no "title and first sentence"

out=$(f "pelican cache storage memory disk" --json)
echo "$out" | python3 -I -c 'import json,sys;r=json.load(sys.stdin);f=[x["file"] for x in r];sys.exit(not(f==["wiki/decisions/0002-new-cache.md"]))' \
  && ok "superseded 0001 replaced by 0002" || no "superseded: $out"
out=$(f "walrus ledger rotation weekly")
echo "$out" | grep -q '0003-nostatus' && ok "no Status line = live" || no "no Status line = live"

out=$(f "mango blender noise" --limit-lessons 1 --limit-decisions 0)
[ "$(echo "$out" | grep -c '^lesson')" = 1 ] && ok "limit lessons" || no "limit lessons"
out=$(f "pelican walrus kiwi mango quartz" --limit-lessons 0 --limit-decisions 1)
[ "$(echo "$out" | grep -c '^decision')" = 1 ] && ! echo "$out" | grep -q '^lesson' \
  && ok "limit decisions" || no "limit decisions: $out"

# path boost: both notes match "kiwi bananas cellar"; path decides
w $L/10-pathy.md "# Lesson: tool ordering (#10)

Kiwi bananas cellar. Run tools/special-tool first. Padding words follow to make this note longer than the others: alpha beta gamma delta epsilon zeta theta iota kappa lambda sigma omega."
git -C "$R" add -A; git -C "$R" -c user.name=t -c user.email=t@t commit -qm p
a=$(f "kiwi bananas cellar" | head -1)
b=$(f "kiwi bananas cellar" --paths tools/special-tool | head -1)
! echo "$a" | grep -q '10-pathy' && echo "$b" | grep -q '10-pathy' && ok "path boost reorders: 10-pathy first" || no "path boost: $a / $b"
c=$(f "kiwi bananas cellar tools/clock-sync" | head -1)
echo "$c" | grep -q '2-quartz\|10-pathy\|1-kiwi' && ok "path-like word in text used" || no "path-like word"

out=$(f "fix it please soon"); rc=$?
[ $rc -eq 0 ] && [ -z "$out" ] && ok "vague query: empty, exit 0" || no "vague query"
out=$(f "kiwi bananas"); [ -z "$out" ] && ok "2 rare words: empty" || no "2 rare words"

# untracked file is not indexed; a committed change rebuilds
w $L/11-zebra.md "# Lesson: zebra giraffe antelope herd (#11)

Zebra giraffe antelope herd migration."
out=$(f "zebra giraffe antelope herd")
[ -z "$out" ] && ok "untracked file not indexed" || no "untracked indexed"
n1=$(ls "$T"/state/recall | wc -l)
git -C "$R" add -A; git -C "$R" -c user.name=t -c user.email=t@t commit -qm z
out=$(f "zebra giraffe antelope herd")
echo "$out" | head -1 | grep -q '11-zebra' && ok "index rebuilt after commit" || no "rebuild"
n2=$(ls "$T"/state/recall | wc -l)
[ "$n1" = 1 ] && [ "$n2" = 1 ] && ok "one index file kept" || no "index files $n1 $n2"

# speed on a warm index (fail only over 1 s)
s=$(date +%s%N); f "zebra giraffe antelope herd" >/dev/null; e=$(date +%s%N)
ms=$(( (e - s) / 1000000 )); echo "     warm query: ${ms} ms"
[ $ms -lt 1000 ] && ok "warm query under 1 s" || no "warm query slow"

# the real checkout: the card's own example
out=$(python3 -I "$D/tools/find-relevant-notes" "protected merge needs review" | head -1)
if [ -f "$D/wiki/lessons/1152-protected-merge-needs-review-first.md" ] && git -C "$D" ls-files --error-unmatch wiki/lessons/1152-protected-merge-needs-review-first.md >/dev/null 2>&1; then
  echo "$out" | grep -q 1152-protected-merge && ok "real wiki: 1152 first" || no "real wiki: $out"
fi
exit $fail
