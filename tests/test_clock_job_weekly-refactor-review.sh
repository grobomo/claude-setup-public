#!/bin/bash
# Test (#3982): weekly-refactor-review files one card for a copy-pasted function on Friday only, no behavior-change wording.
R=$(cd "$(dirname "$0")/.." && pwd)
j=$R/modules/clock/user-jobs.d/weekly-refactor-review
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/tree/tools" "$T/tree/modules/m"
fn() { printf 'def %s(xs):\n    """doc %s"""\n    out = []\n    for x in xs:\n        if x:\n            out.append(x * 2)\n    return out\n' "$1" "$1"; }
fn clean_a >"$T/tree/tools/a.py"
fn clean_b >"$T/tree/modules/m/b.py"
printf 'def tiny(x):\n    return x\n' >"$T/tree/tools/c.py"
printf 'def tiny(x):\n    return x\n' >"$T/tree/modules/m/d.py"
printf '#!/bin/bash\necho "$1" >>%s/cards\ncat "$2" >>%s/cards\n' "$T" "$T" >"$T/add"; chmod +x "$T/add"
run() { RR_DOW=$1 RR_ROOT=$T/tree RR_BOARD=$T/add bash "$j" >/dev/null 2>&1; }
run 4; [ ! -e "$T/cards" ] && ok "Thursday files nothing" || no "Thursday filed"
run 5
[ "$(grep -c '^Share one helper' "$T/cards")" = 1 ] && ok "one card for the copied function" || no "card count"
grep -q 'tools/a.py:1' "$T/cards" && grep -q 'modules/m/b.py:1' "$T/cards" && ok "both locations named" || no "locations"
grep -q '^Behavior stays the same; all tests must still pass' "$T/cards" && ok "behavior line" || no "behavior line"
grep -qiE 'behaviou?r change|change (the )?behaviou?r|new feature' "$T/cards" && no "change wording" || ok "no behavior-change wording"
grep -q tiny "$T/cards" && no "short function got a card" || ok "under 6 lines: no card"
rm -f "$T/cards"
rm "$T/tree/modules/m/b.py"
run 5; [ ! -e "$T/cards" ] && ok "no copy: no card" || no "filed without a copy"
rm -f "$T/cards"
for n in 1 2 3 4 5; do
  for d in tools modules/m; do printf 'def f%s(xs):\n    a = 1\n    b = 2\n    c = 3\n    d = %s\n    e = 5\n    return a\n' "$n" "$n" >"$T/tree/$d/g$n.py"; done
done
run 5
[ "$(grep -c '^Share one helper' "$T/cards")" = 3 ] && ok "cap of 3 cards" || no "cap"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
