# shellcheck shell=bash
# lib.sh: shared helpers for the check-*.sh files (source it, do not run).
# A check prints one line per finding: "HOST: CHECK: DETAIL", exits 0.
# Exit 2+ = the check itself broke. A tool it cannot use (no root) = skip.
HOST=${SCAN_HOST:-$(hostname -s 2>/dev/null || echo unknown)}
finding() { printf '%s: %s: %s\n' "$HOST" "$CHECK" "$*"; }
