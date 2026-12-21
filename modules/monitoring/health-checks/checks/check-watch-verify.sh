#!/bin/sh
# check-watch-verify.sh (#1890, folded from watch-verify.timer, #825):
# runs `tools/watch-verify check` once: tests the live evidence
# watches of cards in Verify and posts the result on the card. Exit 1
# when the tool fails. Env: WATCH_VERIFY (tool path, tests).
here=$(cd "$(dirname "$0")" && pwd)
w=${WATCH_VERIFY:-$here/../../../../tools/watch-verify}
python3 -I "$w" check || { echo "watch-verify check failed"; exit 1; }
