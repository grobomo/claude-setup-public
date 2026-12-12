#!/bin/bash
# Tests manage-wireguard-peers.sh (#169) and that a setup re-run
# keeps the extra peers. Fake wg / wg-quick; no root, no network.
# shellcheck disable=SC2016,SC2034
H=$(cd "$(dirname "$0")/.." && pwd)
M=$H/manage-wireguard-peers.sh
S=$H/setup-wireguard-server.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir "$T/bin"
# Fake wg: logs `set`, fails it on WG_FAIL=1; handshakes from a file.
cat > "$T/bin/wg" <<F
#!/bin/sh
case \$1 in
genkey) echo "PRIVATEPRIVATEPRIVATEPRIVATEPRIVATEPRIVATE=";;
pubkey) cat >/dev/null; echo "SERVERPUBSERVERPUBSERVERPUBSERVERPUBSERVER=";;
set) echo "wg \$*" >> "$T/calls"; [ "\${WG_FAIL:-}" != 1 ];;
show) cat "$T/hs" 2>/dev/null;;
esac
F
# Fake wg-quick strip: needs a file named wg0.conf; fails on WGQ_FAIL=1.
cat > "$T/bin/wg-quick" <<F
#!/bin/sh
echo "wg-quick \$*" >> "$T/calls"
case \$2 in */wg0.conf) ;; *) exit 1;; esac
[ "\${WGQ_FAIL:-}" != 1 ]
F
# Fake ip: route lookup answers with a documentation address.
printf '#!/bin/sh\necho "192.0.2.1 via 203.0.113.1 dev eth0 src 203.0.113.5 uid 0"\n' > "$T/bin/ip"
for t in firewall-cmd systemctl dnf; do printf '#!/bin/sh\n' > "$T/bin/$t"; done
chmod +x "$T/bin/"*
export WG_DIR=$T/wg WG_BIN=$T/bin WG_TEST_NOROOT=1 DNSMASQ_DIR=$T/dnsmasq.d
export WG_PEOPLE_FILE=$T/etc/wg-people
N=$WG_PEOPLE_FILE
C=$WG_DIR/wg0.conf
P=phonephonephonephonephonephonephonephone123=
U=user2user2user2user2user2user2user2user2abc=
V=user3user3user3user3user3user3user3user3abc=
sh "$S" $P >/dev/null 2>&1
: > "$T/calls"

out=$(sh "$M" add user2 $U 2>&1); rc=$?
check "1 add: .3, named block, live wg set, prints phone settings" '[ $rc -eq 0 ] && grep -qx "# user2" "$C" && grep -A2 -x "# user2" "$C" | grep -qx "AllowedIPs = 10.20.30.3/32" && grep -qx "wg set wg0 peer $U allowed-ips 10.20.30.3/32" "$T/calls" && [[ "$out" == *"added at 10.20.30.3."* ]] && [[ "$out" == *SERVERPUB* ]]'
check "1b add prints the ready block: endpoint, port, key (#169)" '[[ "$out" == *"Addresses:   10.20.30.3/32"* && "$out" == *"DNS servers: 10.20.30.1"* && "$out" == *"Endpoint:    203.0.113.5:51820"* && "$out" == *"Allowed IPs: 10.20.30.1/32"* && "$out" == *"    SERVERPUB"* ]]'

check "2 config checked by wg-quick strip, mode 600, phone kept" 'grep -q "wg-quick strip .*/wg0.conf" "$T/calls" && [ "$(stat -c %a "$C")" = 600 ] && grep -qx "PublicKey = $P" "$C"'
cp "$C" "$T/before"
out=$(sh "$M" add user2 $V 2>&1); rc=$?
check "3 duplicate name refused, file unchanged" '[ $rc -eq 2 ] && cmp -s "$C" "$T/before"'
out=$(sh "$M" add user3 $U 2>&1); rc=$?
check "4 duplicate key refused" '[ $rc -eq 2 ] && cmp -s "$C" "$T/before"'
out=$(sh "$M" add other $P 2>&1); rc=$?
check "4b phone key reused for a new name refused" '[ $rc -eq 2 ]'
: > "$T/calls"
out=$(WGQ_FAIL=1 sh "$M" add user3 $V 2>&1); rc=$?
check "5 config check fails: nothing live, file unchanged" '[ $rc -eq 2 ] && ! grep -q "^wg set" "$T/calls" && cmp -s "$C" "$T/before"'
out=$(WG_FAIL=1 sh "$M" add user3 $V 2>&1); rc=$?
check "6 live change fails: file unchanged" '[ $rc -eq 2 ] && cmp -s "$C" "$T/before"'
out=$(sh "$M" add user3 $V 2>&1); rc=$?
check "7 second person gets .4" '[ $rc -eq 0 ] && grep -A2 -x "# user3" "$C" | grep -qx "AllowedIPs = 10.20.30.4/32"'
check "N1 names file after adds: ADDR=NAME, 644, no keys (#177)" 'grep -qx "10.20.30.3=user2" "$N" && grep -qx "10.20.30.4=user3" "$N" && grep -qx "10.20.30.2=phone" "$N" && [ "$(stat -c %a "$N")" = 644 ] && ! grep -qE "$U|$V|$P|PublicKey" "$N"'
for b in "User2" "a;b" "" "x_y" "abcdefghijklmnopqrstu"; do out=$(sh "$M" add "$b" $V 2>&1); rc=$?
check "8 bad name refused: [$b]" '[ $rc -eq 2 ]'; done
for b in "bad;key" "abc=" "${V%=}x"; do out=$(sh "$M" add user9 "$b" 2>&1); rc=$?
check "9 bad key refused: [$b]" '[ $rc -eq 2 ]'; done
now=$(date +%s); printf '%s\t%s\n%s\t0\n' $U $((now-120)) $V > "$T/hs"
out=$(sh "$M" list 2>&1); rc=$?
check "10 list: names, addresses, last seen" '[ $rc -eq 0 ] && echo "$out" | grep -qE "^phone +10\.20\.30\.2 +never" && echo "$out" | grep -qE "^user2 +10\.20\.30\.3 +2 min ago" && echo "$out" | grep -qE "^user3 +10\.20\.30\.4 +never"'
: > "$T/calls"
out=$(sh "$M" remove user2 2>&1); rc=$?
check "11 remove: live remove, block gone, others kept" '[ $rc -eq 0 ] && grep -qx "wg set wg0 peer $U remove" "$T/calls" && ! grep -q "$U" "$C" && ! grep -qx "# user2" "$C" && grep -qx "PublicKey = $P" "$C" && grep -qx "PublicKey = $V" "$C" && grep -c "^\[Peer\]" "$C" | grep -qx 2'
check "N2 remove drops the name, keeps the rest (#177)" '! grep -q "=user2$" "$N" && grep -qx "10.20.30.4=user3" "$N"'
cp "$N" "$T/n.keep"; out=$(WG_FAIL=1 sh "$M" remove user3 2>&1)
check "N3 failed remove leaves names unchanged (#177)" 'cmp -s "$N" "$T/n.keep"'
out=$(sh "$M" remove user2 2>&1); rc=$?
check "12 remove unknown refused" '[ $rc -eq 2 ]'
cp "$C" "$T/before"
out=$(WG_FAIL=1 sh "$M" remove user3 2>&1); rc=$?
check "13 remove: live fails -> file unchanged" '[ $rc -eq 2 ] && cmp -s "$C" "$T/before"'
out=$(sh "$M" add user2 $U 2>&1); rc=$?
check "14 freed address .3 reused" '[ $rc -eq 0 ] && grep -A2 -x "# user2" "$C" | grep -qx "AllowedIPs = 10.20.30.3/32"'
cp "$C" "$T/keep"; sh "$M" remove phone >/dev/null 2>&1
out=$(sh "$M" add user4 user4user4user4user4user4user4user4user4abc= 2>&1); rc=$?
check "14b .2 stays reserved for the phone even after its removal" '[ $rc -eq 0 ] && ! grep -qx "AllowedIPs = 10.20.30.2/32" "$C"'
cp "$T/keep" "$C"
out=$(sh "$S" 2>&1); rc=$?
check "15 setup re-run keeps other peers and the phone key" '[ $rc -eq 0 ] && grep -qx "PublicKey = $P" "$C" && grep -qx "PublicKey = $U" "$C" && grep -qx "PublicKey = $V" "$C" && grep -c "^\[Peer\]" "$C" | grep -qx 3 && grep -c "# phone" "$C" | grep -qx 1'
out=$(WG_NET=10.66.66 sh "$S" 2>&1); rc=$?
check "16 setup with a new WG_NET moves peers (same last number)" '[ $rc -eq 0 ] && grep -A2 -x "# user2" "$C" | grep -qx "AllowedIPs = 10.66.66.3/32" && grep -A2 -x "# user3" "$C" | grep -qx "AllowedIPs = 10.66.66.4/32" && ! grep -q 10.20.30 "$C"'
# phone block not first: re-run without key must still take the phone key.
out=$(sh "$M" remove user2 2>&1); awk '/^\[Peer\]/{p++} p!=1' "$C" > "$T/x"
printf '\n[Peer]\n# phone\nPublicKey = %s\nAllowedIPs = 10.66.66.2/32\n' $P >> "$T/x"; cp "$T/x" "$C"
out=$(WG_NET=10.66.66 sh "$S" 2>&1); rc=$?
check "17 re-run reads the phone key from the phone block" '[ $rc -eq 0 ] && grep -A1 -x "# phone" "$C" | grep -qx "PublicKey = $P" && grep -A1 -x "# user3" "$C" | grep -qx "PublicKey = $V"'
X=user4user4user4user4user4user4user4user4abc=
out=$(WG_ENDPOINT=vpn.example.org sh "$M" add user4 $X 2>&1); rc=$?
check "17b WG_ENDPOINT wins over the route lookup (#169)" '[ $rc -eq 0 ] && [[ "$out" == *"Endpoint:    vpn.example.org:51820"* ]]'
printf '#!/bin/sh\nexit 1\n' > "$T/bin/ip"
out=$(sh "$M" add user5 user5user5user5user5user5user5user5user5abc= 2>&1); rc=$?
check "17c no route: placeholder plus a hint (#169)" '[ $rc -eq 0 ] && [[ "$out" == *"SERVER_PUBLIC_IP:51820"* && "$out" == *WG_ENDPOINT* ]]'
rm -f "$N"; out=$(sh "$M" sync-names 2>&1); rc=$?
check "N4 sync-names rewrites a missing file, prints count (#177)" '[ $rc -eq 0 ] && grep -qx "10.66.66.3=user4" "$N" && [[ "$out" == *"name(s)"* ]]'
out=$(WG_PEOPLE_FILE=/dev/null/x sh "$M" add user6 user6user6user6user6user6user6user6user6abc= 2>&1); rc=$?
check "N5 names unwritable: peer still added, warning (#177)" '[ $rc -eq 0 ] && grep -qx "# user6" "$C" && [[ "$out" == *"Warning: could not write /dev/null/x"* ]]'
out=$(WG_PEOPLE_FILE=/dev/null/x sh "$M" sync-names 2>&1); rc=$?
check "N6 sync-names unwritable -> exit 1 (#177)" '[ $rc -eq 1 ]'
rm "$C"; out=$(sh "$M" list 2>&1); rc=$?
check "18 no config: clear refusal" '[ $rc -eq 2 ] && [[ "$out" == *setup-wireguard-server* ]]'
echo "---"; echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
