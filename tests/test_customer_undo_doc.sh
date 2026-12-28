#!/usr/bin/env bash
# #3642: wiki/howto/customer-undo-assisted-session.md keeps its shape:
# an Index line, numbered steps each with a Check: and an Undo: line,
# code blocks <= 38 columns, the provider named only as "your
# provider", and step 8 of assisted-console-run.md links the page.
# PAGE / RUN override the pages (mutations).
# Usage: bash tests/test_customer_undo_doc.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$D/wiki/howto/customer-undo-assisted-session.md}
RUN=${RUN:-$D/wiki/howto/assisted-console-run.md}
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

grep -q '^<!-- Index: ' "$PAGE" && ok "Index line" || bad "no Index line"
# every step: Check: and Undo: line
out=$(awk '
  function end_step() { if (n > 0) {
    if (!chk) print "FAIL step " n ": no Check: line"
    if (!und) print "FAIL step " n ": no Undo: line" } }
  /^### [0-9]+\. / {end_step(); n++; chk=0; und=0}
  /^Check: / {chk=1}
  /^Undo: / {und=1}
  END {end_step(); if (n < 6) print "FAIL only " n " steps"}' "$PAGE")
if [ -z "$out" ]; then ok "Check: and Undo: in every step"
else echo "$out"; bad "Check:/Undo: lines"; fi
long=$(awk '/^```/ {b=!b; next} b && length($0) > 38 {print length($0)": "$0}' "$PAGE")
[ -z "$long" ] && ok "code blocks <= 38 columns" || { echo "$long"; bad "code block over 38 columns"; }
grep -q 'KEYHASH12' "$PAGE" && ok "names KEYHASH12" || bad "no KEYHASH12"
for w in 'authorized_keys' 'password' 'sub-user' 'token'; do
  grep -q -- "$w" "$PAGE" || bad "page lacks $w"
done
grep -qi 'your provider' "$PAGE" && ok "your provider" || bad "no 'your provider'"
# step 8's Undo: line links the new page; the Open list lost the key item
s8=$(awk '/^### 8\. /{f=1;next} /^### 9\. /{f=0} f' "$RUN")
echo "$s8" | grep '^Undo: ' | grep -q 'customer-undo-assisted-session.md' &&
  ok "step 8 Undo links the page" || bad "step 8 Undo does not link the page"
awk '/^## Open/{f=1} f' "$RUN" | grep -qi 'added SSH key' &&
  bad "Open list still has the key removal" || ok "Open list dropped key removal"
bash "$D/tests/test_assisted_console_run_doc.sh" >/dev/null 2>&1 &&
  ok "assisted console run test passes" || bad "assisted console run test fails"
echo "failures: $fails"
[ "$fails" = 0 ]
