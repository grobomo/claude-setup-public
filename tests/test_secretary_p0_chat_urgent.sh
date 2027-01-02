#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4993: a chat item titled "P0 ..." counts in `secretary urgent`.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export CLAUDE_AGENT=claude SECRETARY_DB=$T/s.db BOARD_CMD="" LINK_REPO=""
S=$ROOT/tools/secretary; fail=0
chk() { if [ "$2" = "$3" ]; then echo "PASS  $1"; else echo "FAIL  $1 (got $2, want $3)"; fail=1; fi; }
u() { $S status 2>&1 | sed -n 's/.*urgent \([0-9]*\),.*/\1/p'; }
$S add-local chat "chat (new issue?): a P1 thing" body >/dev/null
chk "P1 chat is not urgent" "$(u)" 0
$S add-local chat "P0 chat (new issue?): down" body >/dev/null
chk "P0 chat counts" "$(u)" 1
$S add-local chat "SUSPECT (x): P0 chat (new issue?): y" body >/dev/null
chk "suspect-tagged P0 counts" "$(u)" 2
$S add-local chat "chat about #5: P0 in the middle" body >/dev/null
chk "P0 not at the start is not urgent" "$(u)" 2
exit $fail
