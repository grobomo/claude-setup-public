#!/bin/bash
# shellcheck disable=SC1091
# check-sshd-settings.sh: effective sshd settings vs the ssh baseline
# (modules/hardening/ssh/enable-ssh-key-only-login.sh). Skips (exit 0, no
# finding) when sshd -T is not readable without root.
# Env: SCAN_SSHD_T_CMD (default "sshd -T")
CHECK=sshd-settings; . "$(dirname "$0")/lib.sh"
out=$(${SCAN_SSHD_T_CMD:-sshd -T} 2>/dev/null) || { echo "sysadmin-scan: $CHECK skipped (sshd -T not readable)" >&2; exit 0; }
want="passwordauthentication no
kbdinteractiveauthentication no
permitrootlogin no
pubkeyauthentication yes
x11forwarding no"
while read -r k v; do
  got=$(echo "$out" | awk -v k="$k" '$1==k{print $2; exit}')
  [ "$got" = "$v" ] || finding "sshd $k is '${got:-unset}', baseline '$v'"
done <<<"$want"
exit 0
