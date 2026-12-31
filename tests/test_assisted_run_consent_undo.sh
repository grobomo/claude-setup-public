#!/usr/bin/env bash
# #3879 (pin of #1199): the step 4 Undo of wiki/howto/assisted-console-run.md
# is a runnable block: tools/forget-customer-records --dry-run, then for
# real. The test takes the block from the page, fills the two placeholders,
# runs it on a consent log written by tools/record-consent-acceptance for
# issue #1 and #2, and wants no #1 line left and the #2 line byte for byte.
# PAGE overrides the page (mutations).
# Usage: bash tests/test_assisted_run_consent_undo.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$D/wiki/howto/assisted-console-run.md}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

# step 4 section, then the fenced block after its Undo: line
awk '/^### 4\. /{f=1; next} /^### /{f=0} f' "$PAGE" >"$T/s4"
awk '/^Undo: /{u=1} u && /^```$/ {if (b) exit; b=1; next} u && b' "$T/s4" >"$T/block"
[ -s "$T/block" ] && ok "step 4 Undo has a code block" || bad "no code block after the step 4 Undo line"
long=$(awk 'length($0) > 38 {print}' "$T/block")
[ -z "$long" ] && ok "every code line <= 38 columns" || bad "line over 38 columns: $long"
grep -q '^tools/forget-customer-records \\$' "$T/block" &&
  ok "block runs forget-customer-records" || bad "block does not run forget-customer-records"
[ "$(grep -c '^tools/forget-customer-records' "$T/block")" = 2 ] && grep -n -e '--dry-run' "$T/block" >/dev/null &&
  [ "$(grep -n -e '--dry-run' "$T/block" | head -1 | cut -d: -f1)" -lt "$(grep -n '^tools/forget-customer-records' "$T/block" | tail -1 | cut -d: -f1)" ] &&
  ok "dry run first, then the real run" || bad "block is not a dry run then a real run"
grep -q '<setup-issue-ref>' "$T/block" && grep -q '<private-dir>' "$T/block" &&
  ok "both placeholders present" || bad "placeholder missing"

# fill the placeholders and run it on a temp log
L=$T/priv/consent.log; mkdir "$T/priv"
line=$("$D/tools/render-consent" no-billing | tail -1)
for i in 'o/setup-a#1' 'o/setup-a#2'; do
  "$D/tools/record-consent-acceptance" --profile no-billing --issue "$i" --log "$L" --line "$line" >/dev/null ||
    bad "could not record $i"
done
grep '"o/setup-a#2"' "$L" >"$T/want2"
sed -e "s|<setup-issue-ref>|'o/setup-a#1'|" -e "s|<private-dir>|$T/priv|" "$T/block" >"$T/run.sh"
# dry run part alone must change nothing
cp "$L" "$T/before"
sed -n '1,/--dry-run/p' "$T/run.sh" >"$T/dry.sh"
(cd "$D" && bash "$T/dry.sh") >"$T/dry.out" 2>&1
cmp -s "$L" "$T/before" && grep -q 'removed 1 lines' "$T/dry.out" && ok "dry run counts 1 line, writes nothing" || bad "dry run: $(cat "$T/dry.out")"
(cd "$D" && bash "$T/run.sh") >"$T/run.out" 2>&1; rc=$?
[ $rc = 0 ] && ok "block exits 0" || bad "block exit $rc: $(cat "$T/run.out")"
! grep -q '"o/setup-a#1"' "$L" && ok "no line for #1 left" || bad "#1 line still there"
[ "$(cat "$L")" = "$(cat "$T/want2")" ] && [ -s "$T/want2" ] && ok "#2 line kept byte for byte" || bad "#2 line changed or lost"

# the test must fail on a page whose block names a wrong flag (no recursion
# when PAGE is already a mutant)
if [ -z "${MUTANT:-}" ]; then
  sed 's/^  --issue <setup-issue-ref>/  --issues <setup-issue-ref>/' "$PAGE" >"$T/bad.md"
  if MUTANT=1 PAGE="$T/bad.md" bash "$0" >/dev/null 2>&1; then
    bad "mutant passed: wrong flag --issues"
  else ok "mutant fails: wrong flag --issues"; fi
fi
[ $fails = 0 ] && echo "all ok" && exit 0
echo "$fails failed"; exit 1
