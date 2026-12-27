#!/bin/sh
# run-secretary-l2.sh LEVEL REF...: L2 triage of each issue REF, one after
# another. Started by run-secretary.sh as its own unit (#3440), so a slow
# L2 never holds the 2-min secretary pass. Exit 3 (daily cap) is quiet.
L1=$1; shift
LOG=${LOG:-${STATE_DIR:-$HOME/.local/state/claude-setup}/claude-work.log}
for ref in "$@"; do
  t=$(timeout 330 python3 -I "$L1" "$ref" 2>&1) || { [ $? -eq 3 ] || echo "$(date '+%F %T') secretary: L2 $ref: $(echo "$t" | tail -n 1 | cut -c1-200)" >> "$LOG"; }
done
