#!/bin/bash
# check-cloud-cert-expiry.sh: alarm when the cloud leaf cert expires
# within 14 days (#1387, part 3 of #1359).
#   check-cloud-cert-expiry.sh [CERT]
# CERT default /etc/cloud-cert/leaf.crt. Env:
#   CLOUD_CERT_READ_CMD  command that prints the cert (default "cat";
#                        the helper from part 1 plugs in here)
#   CLOUD_CERT_DAYS      threshold in days (default 14)
#   BOARD_CMD            board tool (default tools/board next to repo)
#   CLOUD_CERT_STATE     dir for the "already alarmed" stamp
# Under the threshold, expired, or unreadable: adds ONE P1 card per
# expiry date (a stamp stops a new card every day) and exits 1.
# The cards carry --label P1 and --label this-host.
# No file at CERT (cert never installed, #3705): prints
# "no cert installed at CERT", one master-log line
# cert.not-installed at level 1, no card, exits 0.
# Otherwise exits 0. Never prints the key (it never reads it).
set -euo pipefail
cert=${1:-/etc/cloud-cert/leaf.crt}
days=${CLOUD_CERT_DAYS:-14}
rd=${CLOUD_CERT_READ_CMD:-cat}
here=$(cd "$(dirname "$0")" && pwd -P)
board=${BOARD_CMD:-$here/../../../tools/board}
state=${CLOUD_CERT_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/cloud-cert}
mlog=${MASTER_LOG_CMD:-$here/../../../tools/master-log}
# ml KIND TEXT [LEVEL]: one master-log line (level 2, subject = cert file
# name; LEVEL optional, default 2); never breaks the check (#2983, part of #1728)
ml() { "$mlog" add cloud-cert "$1" "${3:-2}" "$(basename "$cert")" "$2" >/dev/null 2>&1 || true; }

if [ ! -e "$cert" ]; then
  echo "no cert installed at $cert"
  ml cert.not-installed "no cert installed" 1
  exit 0
fi
pem=$($rd "$cert" 2>/dev/null) || pem=
if [ -z "$pem" ] || ! end=$(printf '%s\n' "$pem" | openssl x509 -noout -enddate 2>/dev/null); then
  end="unreadable"
  why="cannot read a valid cert at $cert"
  ml cert.check-failed "cannot read a valid cert"
elif printf '%s\n' "$pem" | openssl x509 -noout -checkend $((days * 86400)) >/dev/null; then
  exit 0
else
  why="cert expires within $days days ($end)"
  ml cert.expiring "expires within $days days"
fi
stamp=$state/alarmed.$(printf '%s' "$end" | tr -c 'A-Za-z0-9' _)
if [ -e "$stamp" ]; then
  echo "alarm already raised for: $end"; exit 1
fi
body="The cloud leaf cert needs renewal: $why. Get a new cert and key, run install-cloud-leaf-cert.sh (modules/security/cloud-cert). Raised by check-cloud-cert-expiry.sh (#1387)."
"$board" add Queued "Cloud leaf cert expires soon: renew it" "$body" --label P1 --label this-host
mkdir -p "$state"; : > "$stamp"
echo "ALARM: $why"; exit 1
