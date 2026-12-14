#!/bin/sh
# Tests make-log-request.sh + sign-log-cert.sh (#68 log forwarding).
# Needs: openssl, base64. Run: sh tests/test_sign_log_cert.sh
# shellcheck disable=SC2015,SC2016,SC2034  # vars are used inside eval
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
MK="$HERE/make-log-request.sh"; SG="$HERE/sign-log-cert.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { pass=$((pass + 1)); }
bad() { fail=$((fail + 1)); echo "FAIL: $*"; }
check() { if eval "$2"; then ok; else bad "$1"; fi; }
mkca() { openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout "$1.key" -out "$1.crt" -days 30 -subj "/CN=$1" 2>/dev/null; }
cd "$T" || exit 2
mkca ca; mkca other
export FLEET_LOG_CA_CERT; FLEET_LOG_CA_CERT=$(cat ca.crt)
export FLEET_LOG_CA_KEY; FLEET_LOG_CA_KEY=$(cat ca.key)
sign() { LOG_NAME=$1 LOG_CSR_B64=$2 sh "$SG" > out 2> err; rc=$?; }

# make-log-request
CSR=$(sh "$MK" host1.example.org "$T/k.key"); rc=$?
check "1 request made" '[ $rc = 0 ] && [ "$(printf %s "$CSR" | wc -l)" = 0 ]'
check "2 key is 0600" '[ "$(stat -c %a k.key)" = 600 ]'
P1=$(openssl pkey -in k.key -pubout)
sh "$MK" host1.example.org "$T/k.key" > /dev/null
check "3 rerun keeps the key" '[ "$(openssl pkey -in k.key -pubout)" = "$P1" ]'
sh "$MK" 'bad name;x' "$T/k2.key" > /dev/null 2>&1; rc=$?
check "4 bad name refused, no key" '[ $rc = 2 ] && [ ! -e k2.key ]'

# sign: happy path
sign host1.example.org "$CSR"
check "5 signs" '[ $rc = 0 ] && openssl verify -CAfile ca.crt out >/dev/null'
check "6 SAN is the name" 'openssl x509 -in out -noout -ext subjectAltName | grep -qx "    DNS:host1.example.org"'
check "7 client+server, not a CA" 'openssl x509 -in out -noout -ext extendedKeyUsage,basicConstraints | grep -q "TLS Web Server Authentication, TLS Web Client Authentication" && openssl x509 -in out -noout -ext basicConstraints | grep -q "CA:FALSE"'
check "8 cert matches the host key" '[ "$(openssl x509 -in out -noout -pubkey)" = "$P1" ]'
check "9 stdout is only the cert" '[ "$(head -1 out)" = "-----BEGIN CERTIFICATE-----" ] && ! grep -v -e "^-----" -e "^[A-Za-z0-9+/=]*$" out | grep -q .'
check "10 no secret in stderr" '! grep -q "PRIVATE" err'
# the same fields as the role (so rsyslog name checks behave alike)
check "11 no .srl or temp left" '[ -z "$(ls "$T" | grep -E "srl|^tmp")" ]'

# sign: the name comes from the workflow input, not the request
sign other.example.org "$CSR"
check "12 name from input" 'openssl x509 -in out -noout -ext subjectAltName | grep -q "DNS:other.example.org"'

# request asks for CA:TRUE and extra names: ignored
openssl req -new -key k.key -subj /CN=evil -addext "basicConstraints=CA:TRUE" -addext "subjectAltName=DNS:evil.example.org" > evil.csr 2>/dev/null
sign host1.example.org "$(base64 -w0 evil.csr)"
check "13 request extensions ignored" '[ $rc = 0 ] && openssl x509 -in out -noout -ext basicConstraints | grep -q "CA:FALSE" && ! openssl x509 -in out -noout -text | grep -q evil.example'

# refusals
sign 'a;b' "$CSR"
check "14 bad name refused" '[ $rc = 2 ] && [ ! -s out ]'
sign host1.example.org 'not base64!'
check "15 bad base64 refused" '[ $rc = 2 ] && [ ! -s out ]'
sign host1.example.org "$(printf garbage | base64 -w0)"
check "16 garbage CSR refused" '[ $rc = 2 ] && [ ! -s out ]'
# CSR with a broken signature (flip one byte near the end)
openssl req -new -key k.key -subj /CN=x -outform DER > good.der 2>/dev/null
# XOR the last byte so it always changes
# (a fixed byte matched 1 run in 256)
n=$(wc -c < good.der)
b=$(tail -c 1 good.der | od -An -tu1 | tr -d ' ')
head -c $((n - 1)) good.der > tam.der
printf %b "\\0$(printf %03o $((b ^ 1)))" >> tam.der
cmp -s good.der tam.der && echo "BUG: tam.der unchanged"
sign host1.example.org "$(base64 -w0 tam.der)"
check "17 tampered CSR refused" '[ $rc != 0 ] && [ ! -s out ]'
# weak RSA key
openssl genrsa -out rsa1k.key 1024 2>/dev/null
openssl req -new -key rsa1k.key -subj /CN=x 2>/dev/null > rsa1k.csr
sign host1.example.org "$(base64 -w0 rsa1k.csr)"
check "18 RSA 1024 refused" '[ $rc = 2 ] && grep -q 2048 err'
# CA key of another CA
K0=$FLEET_LOG_CA_KEY; FLEET_LOG_CA_KEY=$(cat other.key); sign host1.example.org "$CSR"; FLEET_LOG_CA_KEY=$K0
check "19 CA key mismatch refused" '[ $rc = 2 ] && [ ! -s out ] && grep -q "does not match" err'
# missing secret
K0=$FLEET_LOG_CA_KEY; FLEET_LOG_CA_KEY=; sign host1.example.org "$CSR"; FLEET_LOG_CA_KEY=$K0
check "20 empty CA key refused" '[ $rc = 2 ]'

echo "passed $pass, failed $fail"; [ "$fail" -eq 0 ]
