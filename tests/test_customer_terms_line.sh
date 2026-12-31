#!/usr/bin/env bash
# #4201 (pin of #1199): the accept line the customer copies from the setup
# issue is accepted as is by tools/record-terms-acceptance, and the
# quickstart tells the customer to copy it, never to build it.
. "$(dirname "$0")/lib/hermetic-header.sh"
D=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$D/wiki/howto/customer-setup-issue.md}
QS=${QS:-$D/wiki/howto/customer-quickstart.md}
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
LEAD='To accept, write one comment:'
open=$(awk '/^## Opening text/{s=1} s&&/^```/{if(b)exit; b=1; next} s&&b{print}' "$PAGE")
line=$(grep -x -A1 -F "$LEAD" <<<"$open" | sed -n 2p)
[ -n "$line" ] && ok "form: a line follows the lead-in" || bad "form: no line after the lead-in"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
out=$("$D/tools/record-terms-acceptance" --issue 'o/setup-a#1' --log "$T/log" --line "$line" 2>&1); rc=$?
if [ "$rc" = 0 ] && grep -q recorded <<<"$out"; then ok "recorder takes the shown line"
else bad "recorder refused the shown line (rc=$rc): $out"; fi
grep -q -F "$LEAD" "$QS" && ok "quickstart names the lead-in" || bad "quickstart lacks the lead-in"
grep -q -F "$line" "$QS" && ok "quickstart example is the shown line" || bad "quickstart example differs from the form line"
if grep -qiE 'followed by the version|number after|version written' "$QS"; then bad "quickstart still has a build-the-line sentence"
else ok "quickstart builds no line"; fi
[ "$fails" = 0 ] && echo "all ok" || { echo "$fails failed"; exit 1; }
