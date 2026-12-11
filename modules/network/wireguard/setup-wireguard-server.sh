#!/bin/sh
# setup-wireguard-server.sh v2: WireGuard VPN for ONE phone (#75, #89).
# Server WG_NET.1, phone WG_NET.2, UDP 51820. A friendly name
# (WG_NAME, e.g. claude.internal) answered by dnsmasq on the VPN address
# only. firewalld zone wg-phone (wg0 only): web app 8080/tcp + DNS.
# Distro packages only (wireguard-tools, dnsmasq). The server's private
# key is made here and never printed; the phone makes its own key.
# Usage (root):  sh setup-wireguard-server.sh [PHONE_PUBLIC_KEY]
#   No key: reuse the phone key already in wg0.conf (re-run, new subnet).
# Env: WG_NET (3 octets, default 10.20.30), WG_NAME (default
#   claude.internal; .internal is reserved for private use by ICANN).
# Safe to re-run (keeps the server key and other peers; replaces
#   the phone peer + DNS config).
# Undo: WG_NET=OLD sh setup-wireguard-server.sh (old subnet back);
#   systemctl disable --now wg-quick@wg0 dnsmasq;
#   firewall-cmd --permanent --delete-zone=wg-phone;
#   firewall-cmd --permanent --remove-service=wireguard; --reload
# Test hooks: WG_DIR, DNSMASQ_DIR, WG_BIN (folder of fake tools),
#   WG_TEST_NOROOT=1.
set -eu
D=${WG_DIR:-/etc/wireguard}
DQ=${DNSMASQ_DIR:-/etc/dnsmasq.d}
[ -n "${WG_BIN:-}" ] && PATH=$WG_BIN:$PATH
NET=${WG_NET-10.20.30}
NAME=${WG_NAME-claude.internal}
PORT=51820
ZONE=wg-phone
APP_PORT=8080
# WG_NET: exactly three numbers 0-255 (the /24 network).
o='\([0-9]\{1,3\}\)'
echo "$NET" | grep -qx "$o\.$o\.$o" || { echo "WG_NET must be 3 octets, e.g. 10.20.30"; exit 2; }
for n in $(echo "$NET" | tr . ' '); do
  [ "$n" -le 255 ] || { echo "WG_NET octet over 255: $n"; exit 2; }
done
# WG_NAME: DNS labels (letters, digits, inner hyphens), at least one dot.
echo "$NAME" | grep -qxE '([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z0-9]+' ||
  { echo "WG_NAME must be a DNS name, e.g. claude.internal"; exit 2; }
K=${1:-}
[ -n "$K" ] || [ ! -r "$D/wg0.conf" ] ||
  K=$(awk '/^\[/{ph=0} /^# phone$/{ph=1} ph&&$1=="PublicKey"{print $3; exit}' "$D/wg0.conf")
case $K in
  *[!A-Za-z0-9+/=]*|"") echo "Usage: sh $0 PHONE_PUBLIC_KEY (44 chars, from the app)"; exit 2 ;;
esac
case $K in *=) ;; *) echo "Not a WireGuard key (ends with =)."; exit 2 ;; esac
[ ${#K} -eq 44 ] || { echo "Not a WireGuard key (44 chars)."; exit 2; }
[ "${WG_TEST_NOROOT:-}" = 1 ] || [ "$(id -u)" = 0 ] || { echo "Needs root."; exit 2; }
command -v wg >/dev/null || dnf -y -q install wireguard-tools
command -v dnsmasq >/dev/null || dnf -y -q install dnsmasq
mkdir -p "$D"; chmod 700 "$D"
# Keep the other peers (manage-wireguard-peers.sh, #169): every
# [Peer] block except "phone", moved to the new subnet if WG_NET
# changed (same last number).
X=
if [ -r "$D/wg0.conf" ]; then
  OLD=$(awk '$1=="Address"{print $3; exit}' "$D/wg0.conf")
  X=$(awk -v o="${OLD%.*}." -v n="$NET." '
    function flush() { if (keep) printf "\n%s", buf; buf = "" }
    /^\[/ { flush(); keep = ($0 == "[Peer]") }
    keep && /^# / && buf ~ /^\[Peer\]\n$/ && $2 == "phone" { keep = 0 }
    keep && $1 == "AllowedIPs" && index($3, o) == 1 { $3 = n substr($3, length(o) + 1) }
    { if (keep && NF) buf = buf $0 "\n" }
    END { flush() }' "$D/wg0.conf")
fi
(
umask 077
[ -s "$D/wg0.key" ] || wg genkey > "$D/wg0.key"
wg pubkey < "$D/wg0.key" > "$D/wg0.pub"
cat > "$D/wg0.conf" <<C
# Written by setup-wireguard-server.sh (claude-setup #75). Key: wg0.key
[Interface]
Address = $NET.1/24
ListenPort = $PORT
PostUp = wg set %i private-key $D/wg0.key

[Peer]
# phone
PublicKey = $K
AllowedIPs = $NET.2/32
$X
C
)
chmod 644 "$D/wg0.pub"
mkdir -p "$DQ"
cat > "$DQ/wg0-name.conf" <<C
# Written by setup-wireguard-server.sh (claude-setup #89).
# DNS for the phone over WireGuard: only on the VPN address.
# bind-dynamic: wg0 may come up after dnsmasq starts (dnsmasq(8)).
listen-address=$NET.1
bind-dynamic
domain-needed
bogus-priv
address=/$NAME/$NET.1
local=/${NAME#*.}/
C
chmod 644 "$DQ/wg0-name.conf"
firewall-cmd -q --permanent --add-service=wireguard
firewall-cmd --permanent --get-zones | grep -qw $ZONE ||
  firewall-cmd -q --permanent --new-zone=$ZONE
firewall-cmd -q --permanent --zone=$ZONE --change-interface=wg0
firewall-cmd -q --permanent --zone=$ZONE --add-port=$APP_PORT/tcp
firewall-cmd -q --permanent --zone=$ZONE --add-service=dns
firewall-cmd -q --reload
systemctl enable -q wg-quick@wg0 dnsmasq
systemctl restart wg-quick@wg0
systemctl restart dnsmasq
echo "OK: WireGuard up. For the phone app:"
echo "  server public key: $(cat "$D/wg0.pub")"
echo "  Address: $NET.2/32  DNS: $NET.1"
echo "  AllowedIPs: $NET.1/32  port: $PORT"
echo "  then open http://$NAME:$APP_PORT/"
