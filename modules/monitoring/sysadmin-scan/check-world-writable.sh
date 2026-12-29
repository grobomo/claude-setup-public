#!/bin/bash
# shellcheck disable=SC2034,SC1091
# check-world-writable.sh: files others can write, in dirs a stranger could abuse.
# Env: SCAN_WW_DIRS (default: $HOME /etc /usr/local/bin)
CHECK=world-writable; . "$(dirname "$0")/lib.sh"
for d in ${SCAN_WW_DIRS:-$HOME /etc /usr/local/bin}; do
  [ -d "$d" ] || continue
  n=$(find "$d" -xdev -type f -perm -0002 2>/dev/null | head -20)
  [ -z "$n" ] || finding "world-writable in $d: $(echo "$n" | head -3 | tr '\n' ' ')"
done
exit 0
