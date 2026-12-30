# shellcheck shell=bash
# Shared fake for the router's standing step (#4277, RCA 0040 F4).
# Without ROUTE_STANDING_CMD the router runs the real tools/file-standing-card,
# which runs tools/board add: a test can file a card on the real board.
#   . "$(dirname "$0")/lib/route-standing-fake.sh"
#   route_standing_fake "$T"     # T = the test's temp dir
# Writes $1/standing-fake, logs each call (its args) to
# ${ROUTE_STANDING_LOG:-$1/standing.log} and exports ROUTE_STANDING_CMD.
# The fake files nothing: it prints "nothing due".
route_standing_fake() {
  local d=$1
  export ROUTE_STANDING_LOG=${ROUTE_STANDING_LOG:-$d/standing.log}
  printf '#!/bin/bash\necho "standing $*" >>"%s"\necho "nothing due"\n' \
    "$ROUTE_STANDING_LOG" >"$d/standing-fake"
  chmod +x "$d/standing-fake"
  export ROUTE_STANDING_CMD=$d/standing-fake
}
