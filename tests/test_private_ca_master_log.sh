#!/bin/bash
# #2986: renew-server-cert.sh writes private-ca master-log lines. Fake openssl.
# shellcheck disable=SC2034,SC2016
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/modules/network/private-ca/renew-server-cert.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      log: $(cat "$MASTER_LOG_DIR/master.jsonl" 2>/dev/null)"; fail=$((fail+1)); fi; }
mkdir "$T/bin" "$T/tls" "$T/ml"
for f in int.crt int.key root.crt; do echo x > "$T/tls/$f"; done
cat > "$T/bin/openssl" <<'X'
#!/bin/sh
[ -e "$FAKE_FAIL" ] && [ "$1" = verify ] && exit 1
case "$1" in
  genpkey) while [ $# -gt 0 ]; do [ "$1" = -out ] && echo k > "$2"; shift; done;;
  req) while [ $# -gt 0 ]; do [ "$1" = -out ] && echo r > "$2"; shift; done;;
  x509) if [ "$2" = -req ]; then while [ $# -gt 0 ]; do [ "$1" = -out ] && echo c > "$2"; shift; done
        else echo notAfter=fake; fi;;
esac
exit 0
X
chmod +x "$T/bin/openssl"
export PATH=$T/bin:$PATH TLS_DIR=$T/tls MASTER_LOG_DIR=$T/ml MASTER_LOG_JOURNAL=0 FAKE_FAIL=$T/fail
L=$MASTER_LOG_DIR/master.jsonl
sh "$S" 192.0.2.1 vpn.internal >/dev/null 2>&1; rc=$?
check "1 good run: exit 0, one ca.renewed level 1, subject = cert name" '[ $rc -eq 0 ] && [ "$(grep -c "\"ca.renewed\"" "$L")" = 1 ] && grep -q "\"level\": *1" "$L" && grep -q vpn.internal "$L" && ! grep -q 192.0.2 "$L"'
: > "$L"; touch "$FAKE_FAIL"
sh "$S" 192.0.2.1 vpn.internal >/dev/null 2>&1; rc=$?
check "2 failing verify: exit nonzero, ca.renew-failed level 2, no ca.renewed" '[ $rc -ne 0 ] && grep -q "\"ca.renew-failed\"" "$L" && grep -q "\"level\": *2" "$L" && ! grep -q "\"ca.renewed\"" "$L"'
rm "$FAKE_FAIL"; : > "$L"
sh "$S" >/dev/null 2>&1; rc=$?
check "3 usage error (nothing to renew): exit 2, no line" '[ $rc -eq 2 ] && [ ! -s "$L" ]'
MASTER_LOG_CMD=$T/nonexistent sh "$S" 192.0.2.1 >/dev/null 2>&1; rc=$?
check "4 missing writer: exit code unchanged (0)" '[ $rc -eq 0 ]'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
