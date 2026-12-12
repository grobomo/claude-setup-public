#!/bin/sh
# Server side, step 2 of wiki/plans/https-private-ca.md (#183).
# Makes the intermediate CA key (mode 600, stays here) and prints a
# signing request to paste into iSH on the phone.
# Refuses to replace an existing key (use --new to rotate).
set -eu
D=${TLS_DIR:-$HOME/.config/claude-setup/tls}
mkdir -p "$D"; chmod 700 "$D"
umask 077
if [ -f "$D/int.key" ] && [ "${1:-}" != --new ]; then
  echo "$D/int.key exists; --new to replace it" >&2; exit 3
fi
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 \
  -out "$D/int.key.new"
mv "$D/int.key.new" "$D/int.key"
openssl req -new -key "$D/int.key" -subj "/CN=Private VPN Intermediate" \
  -out "$D/int.csr"
cat "$D/int.csr"
