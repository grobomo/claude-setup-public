#!/bin/sh
# A && B || C below: A is only tests (or ok, which
# returns 0), so C runs only when a test fails.
# shellcheck disable=SC2015
# Server side, step 5 (#183): a 30-day server cert signed by the
# intermediate. Run by a timer every 20 days.
# No CN: OpenSSL checks a CN against the DNS name constraint
# and a bare IP CN fails it; names live in the SAN only.
# Usage: renew-server-cert.sh VPN_IP [NAME.internal]
set -eu
[ $# -ge 1 ] && [ $# -le 2 ] \
  || { echo "usage: $0 VPN_IP [NAME.internal]" >&2; exit 2; }
D=${TLS_DIR:-$HOME/.config/claude-setup/tls}
SAN="IP:$1"; [ $# = 2 ] && SAN="$SAN,DNS:$2"
umask 077
T=$(mktemp -d)
# Master log (#2986): one line per renewal or failure, best effort,
# exit code untouched. MASTER_LOG_CMD replaces tools/master-log (tests).
ml() {
  "${MASTER_LOG_CMD:-$(dirname "$0")/../../../tools/master-log}" add \
    private-ca "$1" "$2" "${NAME_FOR_LOG}" "$3" </dev/null >/dev/null 2>&1 || true
}
NAME_FOR_LOG=${2:-server-cert}
fin() {
  rc=$?; rm -rf "$T"
  [ "$rc" = 0 ] || ml ca.renew-failed 2 "server cert renewal failed (exit $rc)"
}
trap fin EXIT
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 \
  -out "$T/server.key"
openssl req -new -key "$T/server.key" -subj "/O=Private VPN server" -out "$T/s.csr"
cat > "$T/s.ext" <<X
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=serverAuth
subjectAltName=$SAN
authorityKeyIdentifier=keyid
X
openssl x509 -req -in "$T/s.csr" -CA "$D/int.crt" -CAkey "$D/int.key" \
  -days 30 -sha256 -extfile "$T/s.ext" -out "$T/server.crt"
cat "$T/server.crt" "$D/int.crt" > "$T/chain.crt"
openssl verify -x509_strict -CAfile "$D/root.crt" \
  -untrusted "$D/int.crt" "$T/server.crt" >/dev/null
mv "$T/server.key" "$D/server.key"; mv "$T/chain.crt" "$D/server.crt"
ml ca.renewed 1 "server cert renewed"
echo "server cert renewed: $(openssl x509 -in "$D/server.crt" -noout -enddate)"
