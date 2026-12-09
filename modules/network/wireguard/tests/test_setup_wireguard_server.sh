#!/bin/bash
# Tests setup-wireguard-server.sh with fake wg/dnf/firewall-cmd/systemctl.
# v2 (#89): subnet WG_NET, name via dnsmasq, firewalld zone wg-phone.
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
export WG_DIR=$T/wg WG_BIN=$T/bin WG_TEST_NOROOT=1 DNSMASQ_DIR=$T/dnsmasq.d
P=abcdefghijklmnopqrstuvwxyzABCDEFGHIJ0123456=
out=$(sh "$S" $P 2>&1); rc=$?; out1=$out
check "1 exit 0, prints server public key, never the private" '[ $rc -eq 0 ] && [[ "$out" == *SERVERPUB* ]] && [[ "$out" != *PRIVATEPRIVATE* ]]'
check "2 config: default 10.20.30, phone peer, private key by file (not inline)" 'grep -q "PublicKey = $P" "$WG_DIR/wg0.conf" && grep -q "AllowedIPs = 10.20.30.2/32" "$WG_DIR/wg0.conf" && grep -q "Address = 10.20.30.1/24" "$WG_DIR/wg0.conf" && ! grep -q PRIVATEPRIVATE "$WG_DIR/wg0.conf"'
check "3 private key and config mode 600, dir 700" '[ "$(stat -c %a "$WG_DIR/wg0.key")" = 600 ] && [ "$(stat -c %a "$WG_DIR/wg0.conf")" = 600 ] && [ "$(stat -c %a "$WG_DIR")" = 700 ]'
check "4 firewall wireguard service + service enabled/restarted" 'grep -q "add-service=wireguard" "$T/calls" && grep -q "restart wg-quick@wg0" "$T/calls"'
C=$DNSMASQ_DIR/wg0-name.conf
check "9 dnsmasq: name -> VPN address, VPN address only, .internal kept local" 'grep -qx "listen-address=10.20.30.1" "$C" && grep -qx bind-dynamic "$C" && grep -qx "address=/claude.internal/10.20.30.1" "$C" && grep -qx "local=/internal/" "$C" && [ "$(stat -c %a "$C")" = 644 ]'
check "10 firewall: zone wg-phone on wg0 with 8080/tcp + dns; dns never outside the zone" 'grep -q "new-zone=wg-phone" "$T/calls" && grep -q "zone=wg-phone --change-interface=wg0" "$T/calls" && grep -q "zone=wg-phone --add-port=8080/tcp" "$T/calls" && grep -q "zone=wg-phone --add-service=dns" "$T/calls" && ! grep "add-service=dns" "$T/calls" | grep -qv zone=wg-phone'
check "11 dnsmasq installed if missing, enabled + restarted" 'grep -q "dnf .*install dnsmasq" "$T/calls" && grep -q "enable -q .*dnsmasq" "$T/calls" && grep -q "restart dnsmasq" "$T/calls"'
check "12 prints the friendly URL" '[[ "$out1" == *"http://claude.internal:8080/"* ]]'
: > "$T/calls"; out=$(sh "$S" 2>&1); rc=$?
check "13 re-run without key: reuses the phone key from wg0.conf" '[ $rc -eq 0 ] && grep -q "PublicKey = $P" "$WG_DIR/wg0.conf"'
out=$(WG_NET=10.66.66 sh "$S" $P 2>&1); rc=$?
check "14 WG_NET override (undo path)" '[ $rc -eq 0 ] && grep -q "AllowedIPs = 10.66.66.2/32" "$WG_DIR/wg0.conf" && grep -qx "address=/claude.internal/10.66.66.1" "$C"'
for n in 10.20 10.20.30.1 a.b.c 10.20.300 "10.20.30;x"; do out=$(WG_NET=$n sh "$S" $P 2>&1); rc=$?
check "15 bad WG_NET refused: $n" '[ $rc -eq 2 ]'; done
for n in "bad name" "x;y.internal" "-x.internal" ""; do out=$(WG_NAME=$n sh "$S" $P 2>&1); rc=$?
check "16 bad WG_NAME refused: [$n]" '[ $rc -eq 2 ]'; done
echo KEEP > "$WG_DIR/wg0.key"; out=$(sh "$S" $P 2>&1)
check "5 re-run keeps the server key" '[ "$(cat "$WG_DIR/wg0.key")" = KEEP ]'
out=$(sh "$S" 'bad;key' 2>&1); rc=$?
check "6 bad characters: refused" '[ $rc -eq 2 ]'
out=$(sh "$S" abc= 2>&1); rc=$?
check "7 wrong length: refused" '[ $rc -eq 2 ]'
out=$(WG_DIR=$T/empty sh "$S" 2>&1); rc=$?
check "8 no key, no old config: usage" '[ $rc -eq 2 ]'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
