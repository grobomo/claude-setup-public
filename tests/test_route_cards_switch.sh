#!/usr/bin/env bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #1923: route-cards-to-workers exits when switch "builds" is new.
set -u
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/st/cutover"
printf '#!/bin/sh\necho "$*" >>"%s/calls"\nexit 9\n' "$T" >"$T/bin/gh"
chmod +x "$T/bin/gh"
export XDG_STATE_HOME=$T/st GH_BIN=$T/bin/gh ROUTE_DB=$T/st/routes.db
export STATE_DIR=$T/st BOARD_CONFIG=/nonexistent
unset STATE CUTOVER_STATE
fail=0; ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
R="python3 -I tools/route-cards-to-workers"
run() { $R --dry-run >"$T/out" 2>&1; }
ok_new() { [ ! -e "$T/calls" ] && [ ! -e "$ROUTE_DB" ] && [ ! -e "$ROUTE_DB.lock" ]; }

echo new >"$T/st/cutover/builds"; run
ok "new: exits 0 with the log line" 'grep -q "builds is new" "$T/out"'
ok "new: no gh call, no db written" ok_new
echo retired >"$T/st/cutover/builds"; run
ok "retired: also does nothing" 'grep -q "builds is new" "$T/out"'
echo old >"$T/st/cutover/builds"; run
ok "old: normal run (no log line)" '! grep -q "builds is new" "$T/out"'
rm "$T/st/cutover/builds"; run
ok "missing word reads as old" '! grep -q "builds is new" "$T/out"'
echo junk >"$T/st/cutover/builds"; run
ok "unknown word reads as old" '! grep -q "builds is new" "$T/out"'
exit $fail
