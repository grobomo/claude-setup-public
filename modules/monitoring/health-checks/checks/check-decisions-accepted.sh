#!/bin/sh
# check-decisions-accepted.sh (#765): alert only, never fixes.
# The live tree is main, so every decision record in it is merged.
# Fail when one still says "Status: proposed" and "manager accepts
# on merge": the post-merge flip (tools/accept-merged-decisions,
# run by the merge sweep and hand-merge-pr) missed it.
# Test hook: DECISIONS_DIR (default: wiki/decisions of this tree).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../../.." && pwd)
exec python3 -I "$root/tools/accept-merged-decisions" --check \
  "${DECISIONS_DIR:-$root/wiki/decisions}"
