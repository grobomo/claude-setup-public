#!/bin/bash
# Fails while a job on a retire line of the Phase 6 page is named as a
# verdict source (draft/verdict) in an accepted decision, with no
# "replacement:" on its retire line. Env: PAGE, DEC_DIR.
R=$(cd "$(dirname "$0")/.." && pwd)
PAGE=${PAGE:-$R/wiki/plans/retire-list-phase6.md}
DEC=${DEC_DIR:-$R/wiki/decisions}
fail=0
# retire line + its indented sub-bullets
blocks=$(awk '/^- retire/{on=1;print;next} /^  /{if(on)print;next} {on=0}' "$PAGE")
for d in $(grep -l '^Status: accepted' "$DEC"/*.md); do
  for job in $(grep -o '`[a-z][a-z0-9-]*`\|[a-z]*-[a-z-]*-pr\b' "$d" | tr -d '`' | sort -u); do
    echo "$blocks" | grep -q "\`$job\`" || continue
    grep -i "$job" "$d" | grep -qi 'draft\|verdict' || continue
    echo "$blocks" | grep "\`$job\`" | grep -q 'replacement:' && continue
    echo "FAIL: $job is retired in $(basename "$PAGE") but is a verdict source in $(basename "$d"), no replacement line"
    fail=1
  done
done
[ $fail = 0 ] && echo "ok: no retired job is an unreplaced verdict source"
exit $fail
