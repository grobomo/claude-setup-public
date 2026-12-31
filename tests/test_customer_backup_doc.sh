#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4552: wiki/howto/customer-backup.md keeps its shape: an Index line,
# numbered steps each with one Check: and one Undo: line, code blocks
# <= 38 columns, ASCII only, no address outside the documentation
# ranges. PAGE overrides the page (mutations).
# Usage: bash tests/test_customer_backup_doc.sh
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$D/wiki/howto/customer-backup.md}
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

grep -q '^<!-- Index: ' "$PAGE" && ok "Index line" || bad "no Index line"
out=$(awk '
  function end_step() { if (n > 0) {
    if (chk != 1) print "FAIL step " n ": " chk " Check: lines"
    if (und != 1) print "FAIL step " n ": " und " Undo: lines" } }
  /^### [0-9]+\. / {end_step(); n++; chk=0; und=0}
  /^Check: / {chk++}
  /^Undo: / {und++}
  END {end_step(); if (n < 9) print "FAIL only " n " steps"}' "$PAGE")
if [ -z "$out" ]; then ok "one Check: and one Undo: per step"
else echo "$out"; bad "Check:/Undo: lines"; fi
long=$(awk '/^```/ {b=!b; next} b && length($0) > 38 {print length($0)": "$0}' "$PAGE")
[ -z "$long" ] && ok "box lines <= 38 columns" || { echo "$long"; bad "box line over 38 columns"; }
LC_ALL=C grep -nP '[^\x00-\x7F]' "$PAGE" >/dev/null && bad "non-ASCII byte" || ok "ASCII only"
ips=$(grep -oE '\b[0-9]{1,3}(\.[0-9]{1,3}){3}\b' "$PAGE" |
  grep -vE '^(192\.0\.2|198\.51\.100|203\.0\.113)\.' || true)
[ -z "$ips" ] && ok "no address outside documentation ranges" || { echo "$ips"; bad "real-looking address"; }
grep -q 'customer-quickstart.md' "$PAGE" && ok "links the quickstart" || bad "no quickstart link"
echo "failures: $fails"
[ "$fails" = 0 ]
