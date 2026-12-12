#!/bin/sh
# A && B || C below: A is only tests (or ok, which
# returns 0), so C runs only when a test fails.
# shellcheck disable=SC2015
# Tests for private-ca scripts (#183). Needs openssl; run in
# the test container. Temp dirs only. Doc IPs (RFC 5737).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export TLS_DIR="$T"/tls ROOT_CA_DIR="$T"/root ROOT_PASS=testpass
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
NET=203.0.113.0 MASK=255.255.255.0

sh "$D"/make-intermediate-request.sh > "$T"/int.csr 2>/dev/null \
  && ok "csr made" || no "csr"
m=$(stat -c %a "$TLS_DIR"/int.key)
[ "$m" = 600 ] && ok "int.key 600" || no "int.key mode $m"
sh "$D"/make-intermediate-request.sh >/dev/null 2>&1 \
  && no "key overwritten" || ok "refuses to replace key"

sh "$D"/make-root-and-sign.sh $NET $MASK < "$T"/int.csr \
  > "$T"/paste.pem 2>/dev/null && ok "root signs" || no "sign"
sh "$D"/install-intermediate.sh "$T"/paste.pem >/dev/null \
  && ok "install ok" || no "install"
sh "$D"/renew-server-cert.sh 203.0.113.5 >/dev/null \
  && ok "server cert ok" || no "renew"
openssl x509 -in "$TLS_DIR"/server.crt -noout -ext subjectAltName \
  | grep -q 'IP Address:203.0.113.5' && ok "SAN ip" || no "SAN"

# outside the subnet: the root must refuse it
sh "$D"/renew-server-cert.sh 198.51.100.7 >/dev/null 2>&1 \
  && no "foreign IP accepted" || ok "foreign IP rejected"

# a cert for example.com signed by our intermediate
printf 'subjectAltName=DNS:example.com\n' > "$T"/e.ext
openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 \
  -nodes -keyout "$T"/e.key -subj /CN=x -out "$T"/e.csr 2>/dev/null
openssl x509 -req -in "$T"/e.csr -CA "$TLS_DIR"/int.crt \
  -CAkey "$TLS_DIR"/int.key -days 1 -extfile "$T"/e.ext \
  -out "$T"/e.crt 2>/dev/null
openssl verify -CAfile "$TLS_DIR"/root.crt -untrusted \
  "$TLS_DIR"/int.crt "$T"/e.crt >/dev/null 2>&1 \
  && no "example.com accepted" || ok "example.com rejected"

# swapped cert: someone else's intermediate
cp "$T"/paste.pem "$T"/good.pem
mv "$TLS_DIR"/int.key "$T"/keep.key
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 \
  -out "$TLS_DIR"/int.key 2>/dev/null
sh "$D"/install-intermediate.sh "$T"/good.pem >/dev/null 2>&1 \
  && no "foreign int accepted" || ok "cert for other key refused"
mv "$T"/keep.key "$TLS_DIR"/int.key

head -c 300 "$T"/paste.pem > "$T"/bad.pem
sh "$D"/install-intermediate.sh "$T"/bad.pem >/dev/null 2>&1 \
  && no "junk accepted" || ok "junk paste refused"

python3 -I "$D"/make-phone-profile.py "$TLS_DIR"/root.crt > "$T"/p.mc \
  && python3 -I -c "
import plistlib,sys,subprocess
d=plistlib.load(open(sys.argv[1],'rb'))
c=d['PayloadContent'][0]
der=subprocess.run(['openssl','x509','-in',sys.argv[2],
 '-outform','DER'],capture_output=True).stdout
assert c['PayloadType']=='com.apple.security.root'
assert c['PayloadContent']==der" "$T"/p.mc "$TLS_DIR"/root.crt \
  && ok "profile holds root" || no "profile"
python3 -I "$D"/make-phone-profile.py "$T"/paste.pem >/dev/null 2>&1 \
  && no "2-cert profile made" || ok "profile refuses 2 certs"
exit $fail
