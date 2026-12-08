#!/bin/bash
# Tests setup-wireguard-server.sh with fake wg/dnf/firewall-cmd/systemctl.
# shellcheck disable=SC2016,SC2034
S=$(cd "$(dirname "$0")/.." && pwd)/setup-wireguard-server.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir "$T/bin"
cat > "$T/bin/wg" <<'F'
#!/bin/sh
case $1 in genkey) echo "PRIVATEPRIVATEPRIVATEPRIVATEPRIVATEPRIVATE=";; pubkey) cat >/dev/null; echo "SERVERPUBSERVERPUBSERVERPUBSERVERPUBSERVER=";; esac
F
for t in firewall-cmd systemctl dnf; do printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\n' $t "$T" > "$T/bin/$t"; done
chmod +x "$T/bin/"*
export WG_DIR=$T/wg WG_BIN=$T/bin WG_TEST_NOROOT=1
P=abcdefghijklmnopqrstuvwxyzABCDEFGHIJ0123456=
out=$(sh "$S" $P 2>&1); rc=$?
check "1 exit 0, prints server public key, never the private" '[ $rc -eq 0 ] && [[ "$out" == *SERVERPUB* ]] && [[ "$out" != *PRIVATEPRIVATE* ]]'
check "2 config: phone peer, private key by file (not inline)" 'grep -q "PublicKey = $P" "$WG_DIR/wg0.conf" && grep -q "AllowedIPs = 10.66.66.2/32" "$WG_DIR/wg0.conf" && ! grep -q PRIVATEPRIVATE "$WG_DIR/wg0.conf"'
check "3 private key and config mode 600, dir 700" '[ "$(stat -c %a "$WG_DIR/wg0.key")" = 600 ] && [ "$(stat -c %a "$WG_DIR/wg0.conf")" = 600 ] && [ "$(stat -c %a "$WG_DIR")" = 700 ]'
check "4 firewall wireguard service + service enabled/restarted" 'grep -q "add-service=wireguard" "$T/calls" && grep -q "restart wg-quick@wg0" "$T/calls"'
echo KEEP > "$WG_DIR/wg0.key"; out=$(sh "$S" $P 2>&1)
check "5 re-run keeps the server key" '[ "$(cat "$WG_DIR/wg0.key")" = KEEP ]'
out=$(sh "$S" 'bad;key' 2>&1); rc=$?
check "6 bad characters: refused" '[ $rc -eq 2 ]'
out=$(sh "$S" abc= 2>&1); rc=$?
check "7 wrong length: refused" '[ $rc -eq 2 ]'
out=$(sh "$S" 2>&1); rc=$?
check "8 no key: usage" '[ $rc -eq 2 ]'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
