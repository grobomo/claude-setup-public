#!/bin/sh
# A && B || C below: A is only tests (or ok, which
# returns 0), so C runs only when a test fails.
# shellcheck disable=SC2015
# Server side, step 4 (#183). Reads the pasted int.crt + root.crt
# (one file, int first) and checks before installing:
#  - int.crt's public key is OUR int.key (not a swapped cert)
#  - int.crt verifies against root.crt, is a CA with pathlen 0
#  - root.crt carries critical DNS and IP name constraints
# Usage: install-intermediate.sh PASTED.pem
set -eu
[ $# = 1 ] || { echo "usage: $0 PASTED.pem" >&2; exit 2; }
D=${TLS_DIR:-$HOME/.config/claude-setup/tls}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
awk -v d="$T" '/BEGIN CERT/{n++} n{print > (d "/c" n ".pem")}' "$1"
[ -f "$T/c1.pem" ] && [ -f "$T/c2.pem" ] && [ ! -f "$T/c3.pem" ] \
  || { echo "need exactly 2 certs (int, root)" >&2; exit 3; }
k1=$(openssl x509 -in "$T/c1.pem" -noout -pubkey)
k2=$(openssl pkey -in "$D/int.key" -pubout)
[ "$k1" = "$k2" ] || { echo "cert is not for our int.key" >&2; exit 3; }
openssl verify -x509_strict -CAfile "$T/c2.pem" "$T/c1.pem" >/dev/null \
  || { echo "intermediate does not verify against root" >&2; exit 3; }
openssl x509 -in "$T/c1.pem" -noout -ext basicConstraints \
  | grep -q 'CA:TRUE, pathlen:0' || { echo "no pathlen 0" >&2; exit 3; }
nc=$(openssl x509 -in "$T/c2.pem" -noout -ext nameConstraints)
echo "$nc" | grep -q critical && echo "$nc" | grep -q 'DNS:' \
  && echo "$nc" | grep -q 'IP:' \
  || { echo "root lacks critical DNS+IP name constraints" >&2; exit 3; }
umask 077
cp "$T/c1.pem" "$D/int.crt"; cp "$T/c2.pem" "$D/root.crt"
echo "installed int.crt, root.crt in $D"
