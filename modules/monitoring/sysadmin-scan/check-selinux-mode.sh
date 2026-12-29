#!/bin/bash
# shellcheck disable=SC2034,SC1091
# check-selinux-mode.sh: SELinux is Enforcing.
# Env: SCAN_SELINUX_CMD (default getenforce)
CHECK=selinux-mode; . "$(dirname "$0")/lib.sh"
v=$(${SCAN_SELINUX_CMD:-getenforce} 2>/dev/null) || exit 0
[ "$v" = Enforcing ] || finding "SELinux is $v, want Enforcing"
exit 0
