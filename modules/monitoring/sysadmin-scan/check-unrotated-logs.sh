#!/bin/bash
# shellcheck disable=SC2034,SC1091
# check-unrotated-logs.sh: big *.log files in the log dir with no rotated copy.
# Env: SCAN_LOG_DIR (/var/log), SCAN_LOG_MAX_MB (100)
CHECK=unrotated-logs; . "$(dirname "$0")/lib.sh"
d=${SCAN_LOG_DIR:-/var/log}
find "$d" -maxdepth 2 -type f -name '*.log' -size +"${SCAN_LOG_MAX_MB:-100}"M 2>/dev/null | while read -r f; do
  compgen -G "$f.*" >/dev/null || compgen -G "$f-*" >/dev/null || finding "$f is over ${SCAN_LOG_MAX_MB:-100} MB with no rotated copy"
done
exit 0
