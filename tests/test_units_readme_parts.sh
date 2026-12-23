#!/bin/bash
# #2507: each part next to these READMEs is named in a bullet head
# (`NAME`: what it is), like modules/backup/README.md. Stricter than
# the "any" match of test_readmes_name_their_parts.sh. Part of #1728.
# ROOT overrides the repo root (mutation tests).
D=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
LIST='
modules/runner
modules/runner/units
modules/runner/roles
modules/phase5
modules/phase5/units
modules/restore
modules/restore/units
modules/briefing/units
'
fail=0 total=0
for dir in $LIST; do
  R=$dir/README.md
  [ -f "$D/$R" ] || { echo "FAIL: no $R"; fail=1; continue; }
  while IFS= read -r name; do
    total=$((total+1))
    awk -v want="\`$name\`" '/^- /{h=$0; sub(/:.*/,"",h); if(index(h,want))f=1} END{exit !f}' \
      "$D/$R" || { echo "FAIL: $R has no bullet head naming \`$name\`"; fail=1; }
  done < <(git -C "$D" ls-files "$dir" | sed "s|^$dir/||" |
    awk -F/ '{print (NF>1)?$1"/":$1}' | sort -u | grep -vxF README.md)
done
[ $fail = 0 ] && echo "ok: $total parts named in bullet heads"
exit $fail
