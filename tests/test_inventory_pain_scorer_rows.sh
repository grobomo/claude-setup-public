#!/usr/bin/env bash
# The pain-scorer unit, its GitHub token credential and the VPS chain copy
# have rows in wiki/inventory/dependencies.md, with every column filled and
# no token-like string in the file (#3183, part of #1728).
set -u
cd "$(dirname "$0")/.." || exit 1
inv=${INVENTORY:-wiki/inventory/dependencies.md}
fail=0
cols=$(grep -m1 '^| Component ' "$inv" | awk -F'|' '{print NF}')
# Rows of the component table: from its header to the first line that
# is not a table row or is another header (#3185).
comp=$(awk '/^\| Component /{t=1; print; next}
  t && (!/^\|/ || /^\| Date /){exit} t{print}' "$inv")
for name in 'pain-scorer.service' 'pain-scorer-github' 'VPS chain copy'; do
  row=$(grep -m1 -F "| $name" "$inv" | grep '^| ')
  if [ -z "$row" ]; then echo "FAIL: no row for $name"; fail=1; continue; fi
  printf '%s\n' "$comp" | grep -qF "| $name" \
    || { echo "FAIL: row $name is not in the Component table"; fail=1; }
  n=$(printf '%s\n' "$row" | awk -F'|' '{print NF}')
  if [ "$n" != "$cols" ]; then echo "FAIL: row $name has $n fields, want $cols"; fail=1; fi
  if printf '%s\n' "$row" | awk -F'|' '{for(i=2;i<NF;i++){g=$i; gsub(/ /,"",g); if(g=="") e=1}} END{exit !e}'; then
    echo "FAIL: row $name has an empty column"; fail=1
  fi
done
grep -F '| pain-scorer-github' "$inv" | grep -q '/etc/credstore/pain-scorer-github' \
  || { echo "FAIL: token row lacks the credential path"; fail=1; }
if grep -qE 'gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9]{20,}' "$inv"; then
  echo "FAIL: token-like string in $inv"; fail=1
fi
[ "$fail" = 0 ] && echo "PASS: pain-scorer inventory rows ok"
exit "$fail"
