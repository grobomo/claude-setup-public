#!/bin/sh
# shellcheck disable=SC2016,SC2034
# Tests role vps_log_cert, pre-signed path (#1112): a cert already
# on the host is used as given, nothing is signed. Uses temp paths,
# so it runs anywhere (no root, no container). Needs ansible-core.
ROLES=$(cd "$(dirname "$0")/.." && pwd)/roles
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 2
export T; pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "$out" | tail -15; fail=$((fail+1)); fi; }
mkca() { openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -keyout "$1.key" -out "$1.crt" -days 30 -subj "/CN=$1" 2>/dev/null; }
mkkey() { openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$1" 2>/dev/null; }
sign() { openssl req -new -key "$1" -subj /CN=h 2>/dev/null | openssl x509 -req -CA "$2.crt" -CAkey "$2.key" -days 30 -out "$3" 2>/dev/null; }
mkca ca; mkca other
mkdir -p d; mkkey d/host.key; mkkey d/wrong.key
sign d/host.key ca d/host.crt
sign d/host.key other d/othercrt.crt
cat > play.yml <<'P'
- hosts: localhost
  connection: local
  gather_facts: false
  vars: {vps_log_cert: "{{ lookup('env', 'T') }}/d/fleet.crt"}
  roles: [vps_log_cert]
  post_tasks:
    - ansible.builtin.debug: {msg: "CERT={{ vps_log_cert }}"}
P
run() { out=$(ANSIBLE_ROLES_PATH=$ROLES ANSIBLE_NOCOLOR=1 ansible-playbook -i localhost, play.yml \
  -e vps_log_ca_cert_src="$T/ca.crt" -e vps_log_ca_cert="$T/d/ca.crt" \
  -e vps_log_key="$T/d/host.key" "$@" 2>&1); rc=$?; }

run -e vps_log_presigned_cert="$T/d/host.crt"
check "1 pre-signed, no CA key: ok" '[ $rc -eq 0 ]'
check "2 role points at the given cert" 'echo "$out" | grep -q "CERT=$T/d/host.crt"'
check "3 nothing signed or written" '[ ! -e "$T/d/fleet.crt" ] && ! ls "$T"/*.srl 2>/dev/null'
run -e vps_log_presigned_cert="$T/d/host.crt" -e vps_log_key="$T/d/wrong.key"
check "4 key and cert mismatch: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "does not match"'
run -e vps_log_presigned_cert="$T/d/othercrt.crt"
check "5 cert from another CA: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "does not match"'
run -e vps_log_presigned_cert="$T/d/nope.crt"
check "6 missing cert file: refused" '[ $rc -ne 0 ] && echo "$out" | grep -q "is missing"'
run
check "7 no variable, no CA key: signing path refuses" '[ $rc -ne 0 ] && echo "$out" | grep -q "vps_log_ca_key_src"'
run -e vps_log_ca_key_src="$T/ca.key"
check "8 no variable: signs as before" '[ $rc -eq 0 ] && [ -s "$T/d/fleet.crt" ] && echo "$out" | grep -q "CERT=$T/d/fleet.crt"'

echo "passed $pass, failed $fail"; [ $fail -eq 0 ]
