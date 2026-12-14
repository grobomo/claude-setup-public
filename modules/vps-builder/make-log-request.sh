#!/bin/sh
# Make this host's log key and certificate request (#68).
# Usage: make-log-request.sh NAME KEY_FILE
#   NAME      host name that goes in the cert (letters, digits, - .)
#   KEY_FILE  where the private key goes (made 0600; kept if it
#             exists, so a rerun gives a request for the same key)
# Prints on stdout ONE line: the request, base64, to paste into the
# sign-log-cert workflow. The key never leaves the host. The request
# is public (it holds no secret).
# Needs: openssl. No root needed if KEY_FILE is in your own folder.
# Exit: 0 ok, 2 bad input.
set -eu
die() { echo "make-log-request: $*" >&2; exit 2; }
[ $# -eq 2 ] || die "usage: make-log-request.sh NAME KEY_FILE"
NAME=$1; KEY=$2
printf '%s' "$NAME" | grep -Eqx '[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?' ||
    die "NAME must be a host name (letters, digits, - and .)"
umask 077
if [ ! -s "$KEY" ]; then
    openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 \
        -out "$KEY" 2>/dev/null || die "cannot make the key at $KEY"
fi
chmod 0600 "$KEY"
openssl req -new -key "$KEY" -subj "/CN=$NAME" | base64 -w0
echo
