#!/bin/bash
# shellcheck disable=SC2034,SC1091
# check-failed-units.sh: failed systemd units (system and user).
# Env: SCAN_FAILED_CMD (default: systemctl --failed, then --user --failed)
CHECK=failed-units; . "$(dirname "$0")/lib.sh"
if [ -n "${SCAN_FAILED_CMD:-}" ]; then out=$($SCAN_FAILED_CMD 2>/dev/null)
else out=$({ systemctl --failed --no-legend --plain; systemctl --user --failed --no-legend --plain; } 2>/dev/null); fi
u=$(echo "$out" | awk 'NF{print $1}' | sort -u | tr '\n' ' ')
[ -z "$u" ] || finding "failed units: $u"
exit 0
