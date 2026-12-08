#!/bin/sh
# setup-wireguard-server.sh v1: WireGuard VPN for ONE phone (#75).
# Server 10.66.66.1, phone 10.66.66.2, UDP 51820. Distro packages only
# (wireguard-tools). The server's private key is made here and never
# printed; the phone makes its own key in the WireGuard app.
# Usage (root):  sh setup-wireguard-server.sh PHONE_PUBLIC_KEY
# Safe to re-run (keeps the server key; replaces the peer).
# Undo: systemctl disable --now wg-quick@wg0;
#   firewall-cmd --permanent --remove-service=wireguard; --reload
# Test hooks: WG_DIR, WG_BIN (folder of fake tools), WG_TEST_NOROOT=1.
set -eu
D=${WG_DIR:-/etc/wireguard}
[ -n "${WG_BIN:-}" ] && PATH=$WG_BIN:$PATH
NET=10.66.66
PORT=51820
K=${1:-}
case $K in
  *[!A-Za-z0-9+/=]*|"") echo "Usage: sh $0 PHONE_PUBLIC_KEY (44 chars, from the app)"; exit 2 ;;
esac
case $K in *=) ;; *) echo "Not a WireGuard key (ends with =)."; exit 2 ;; esac
[ ${#K} -eq 44 ] || { echo "Not a WireGuard key (44 chars)."; exit 2; }
[ "${WG_TEST_NOROOT:-}" = 1 ] || [ "$(id -u)" = 0 ] || { echo "Needs root."; exit 2; }
command -v wg >/dev/null || dnf -y -q install wireguard-tools
mkdir -p "$D"; chmod 700 "$D"
umask 077
[ -s "$D/wg0.key" ] || wg genkey > "$D/wg0.key"
wg pubkey < "$D/wg0.key" > "$D/wg0.pub"; chmod 644 "$D/wg0.pub"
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
C
firewall-cmd -q --permanent --add-service=wireguard
firewall-cmd -q --reload
systemctl enable -q wg-quick@wg0
systemctl restart wg-quick@wg0
echo "OK: WireGuard up. For the phone app:"
echo "  server public key: $(cat "$D/wg0.pub")"
echo "  phone address: $NET.2/32, port: $PORT"
