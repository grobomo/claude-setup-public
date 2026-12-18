#!/bin/bash
# #664: after decision 0068 a protected-path PR needs the manager's OK,
# not the user's review. Fail if the old wording comes back.
cd "$(dirname "$0")/.." || exit 1
FILES=${WORDING_FILES:-"tools/self-merge-pr
wiki/howto/protect-guard-paths.md
wiki/howto/self-merge-worker-prs.md
modules/comms-app/serve-comms-app.py
modules/comms-app/README.md
wiki/plans/workers-do-all-work.md"}
bad=0
while read -r f; do
  if grep -n "user's review" "$f"; then
    echo "FAIL: $f says user's review (use manager's OK, 0068)"; bad=1
  fi
done <<<"$FILES"
# any other live file: "protected" and "user's review" on one line
# (history in decisions/lessons/reviews is kept as written)
hits=$(git grep -n "user's review" -- . ':!wiki/decisions' \
  ':!wiki/lessons*' ':!wiki/reviews' ':!wiki/topics' ':!tests/test_protected_wording.sh' \
  | grep -i protected)
if [ -n "$hits" ]; then echo "FAIL: $hits"; bad=1; fi
[ $bad = 0 ] && echo "ok: no protected/user's review wording"
exit $bad
