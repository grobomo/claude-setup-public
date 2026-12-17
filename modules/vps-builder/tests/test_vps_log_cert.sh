#!/bin/sh
# Tests role vps_log_cert (#68 log forwarding): host makes its own
# key, the CA signs on the controller, rerun only when needed.
# Run as root in a THROWAWAY container (CI: almalinux:10,
# debian:12): it writes to /etc/pki. Needs ansible-core, openssl.
# shellcheck disable=SC2016,SC2034
if [ "$(id -u)" != 0 ] || { [ ! -f /.dockerenv ] && [ ! -f /run/.containerenv ]; }; then
  echo "run as root in a container"; exit 2
fi
HERE=$(cd "$(dirname "$0")" && pwd)
ROLES=$(cd "$HERE/.." && pwd)/roles
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -15; fail=$((fail+1)); fi; }
mkca() { openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout "$1.key" -out "$1.crt" -days 30 -subj "/CN=$1" 2>/dev/null; }
mkca ca; mkca other
cat > play.yml <<'P'
- hosts: localhost
  connection: local
  gather_facts: false
  roles: [vps_log_cert]
P
run() { out=$(ANSIBLE_ROLES_PATH=$ROLES ANSIBLE_NOCOLOR=1 ansible-playbook -i localhost, play.yml -e vps_log_name=log1.example.org "$@" 2>&1); rc=$?; }
C=/etc/pki/tls/certs/fleet-log.crt; K=/etc/pki/tls/private/fleet-log.key
CA=/etc/pki/tls/certs/fleet-log-ca.crt
san() { openssl x509 -in $C -noout -ext subjectAltName | grep -c "DNS:$1"; }
fp() { openssl x509 -in $C -noout -fingerprint; }

run
check "1 no CA paths: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "Set vps_log_ca_cert_src"'
run --check -e vps_log_ca_cert_src="$T/ca.crt" -e vps_log_ca_key_src="$T/ca.key"
check "1b dry run, fresh host: ok" '[ $rc -eq 0 ] && echo "$out" | grep -q "would sign\|Would sign"'
check "1c dry run wrote no key" '[ ! -e $K ] && [ ! -e $C ]'
run -e vps_log_ca_cert_src="$T/ca.crt" -e vps_log_ca_key_src="$T/ca.key"
check "2 first run: ok" '[ $rc -eq 0 ]'
check "3 key is 0600" '[ "$(stat -c %a $K)" = 600 ]'
check "4 cert verifies with CA" 'openssl verify -CAfile $CA $C >/dev/null'
check "5 cert has the name" '[ "$(san log1.example.org)" = 1 ]'
check "6 cert matches key" '[ "$(openssl x509 -in $C -noout -pubkey)" = "$(openssl pkey -in $K -pubout)" ]'
check "7 EKU client+server" 'openssl x509 -in $C -noout -ext extendedKeyUsage | grep -q "TLS Web Server Authentication, TLS Web Client Authentication"'
check "8 no serial file left by CA" '! ls "$T"/*.srl 2>/dev/null'
F1=$(fp); K1=$(openssl pkey -in $K -pubout)
run -e vps_log_ca_cert_src="$T/ca.crt" -e vps_log_ca_key_src="$T/ca.key"
check "9 rerun: nothing changed" '[ $rc -eq 0 ] && echo "$out" | grep -qE "changed=0 .*failed=0" && [ "$(fp)" = "$F1" ]'
run -e vps_log_ca_cert_src="$T/ca.crt" -e vps_log_ca_key_src="$T/ca.key" -e vps_log_name=other.example.org
check "10 name changed: signed again" '[ $rc -eq 0 ] && [ "$(san other.example.org)" = 1 ]'
openssl req -new -key $K -subj /CN=x -out csr 2>/dev/null
echo subjectAltName=DNS:log1.example.org > ext
openssl x509 -req -in csr -CA other.crt -CAkey other.key -days 365 -extfile ext -out $C 2>/dev/null
run -e vps_log_ca_cert_src="$T/ca.crt" -e vps_log_ca_key_src="$T/ca.key"
check "11 cert from other CA: replaced" '[ $rc -eq 0 ] && openssl verify -CAfile $CA $C >/dev/null'
run -e vps_log_ca_cert_src="$T/ca.crt" -e vps_log_ca_key_src="$T/ca.key" -e vps_log_renew_days=400
check "12 expiring soon: signed again" '[ $rc -eq 0 ] && echo "$out" | grep -q "changed=[1-9]"'
check "13 key kept across re-signs" '[ "$(openssl pkey -in $K -pubout)" = "$K1" ]'

rm -rf "$T"
sh "$HERE/test_vps_log_cert_presigned.sh" || fail=$((fail+1))
echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
