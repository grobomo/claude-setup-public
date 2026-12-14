#!/bin/sh
# check-vpn-snapshot.sh [FILE] [MAX_AGE_SEC] (#224): the VPN login
# alert (modules/monitoring/vpn-login-alert) reads a handshake
# snapshot that a root timer rewrites every minute. If that file is
# missing or old, VPN logins go unreported without any error. No root
# needed: only the file's age is read.
set -eu
f=${1:-/run/wg-handshakes/latest}; max=${2:-600}
[ -e "$f" ] || { echo "VPN snapshot missing: $f"; exit 1; }
age=$(( $(date +%s) - $(stat -c %Y "$f") ))
[ "$age" -le "$max" ] || { echo "VPN snapshot ${age}s old (max ${max}s)"; exit 1; }
echo "VPN snapshot ${age}s old"
