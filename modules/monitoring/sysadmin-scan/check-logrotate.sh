#!/bin/bash
# shellcheck disable=SC2034,SC1091
# check-logrotate.sh: logrotate dry run (-d changes nothing); report error lines.
# Env: SCAN_LOGROTATE_CMD (default "logrotate -d /etc/logrotate.conf")
CHECK=logrotate; . "$(dirname "$0")/lib.sh"
out=$(${SCAN_LOGROTATE_CMD:-logrotate -d /etc/logrotate.conf} 2>&1) || true
e=$(echo "$out" | grep -i '^error:' | grep -vi 'permission denied\|Operation not permitted' | head -3)
[ -z "$e" ] || finding "logrotate dry run: $(echo "$e" | tr '\n' ' ')"
exit 0
