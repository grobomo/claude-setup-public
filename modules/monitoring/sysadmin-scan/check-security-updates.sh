#!/bin/bash
# shellcheck disable=SC2034,SC1091
# check-security-updates.sh: pending security advisories (dnf updateinfo).
# Env: SCAN_UPDATES_CMD (default "dnf -q updateinfo list --security")
CHECK=security-updates; . "$(dirname "$0")/lib.sh"
out=$(${SCAN_UPDATES_CMD:-dnf -q updateinfo list --security} 2>/dev/null) || exit 0
n=$(echo "$out" | grep -c '[A-Za-z]')
[ "$n" -eq 0 ] || finding "pending security updates (see dnf updateinfo list --security)"
exit 0
