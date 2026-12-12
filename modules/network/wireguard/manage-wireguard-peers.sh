#!/bin/sh
# manage-wireguard-peers.sh: one WireGuard key per person (#169).
# Plan: wiki/plans/wireguard-key-per-person.md
# Usage (root):
#   sh manage-wireguard-peers.sh add NAME PUBLIC_KEY
#   sh manage-wireguard-peers.sh remove NAME
#   sh manage-wireguard-peers.sh list
#   sh manage-wireguard-peers.sh sync-names
# add: next free address (.3 and up) in the wg0 /24, a named
#   [Peer] block in wg0.conf, applied live with `wg set` (no
#   restart: other tunnels never drop). remove: live at once.
# Safety: name and key are checked strictly first; duplicate
#   name/key refused; the live `wg set` runs before the file
#   moves in, so on any error nothing changes. `wg-quick strip`
#   is only a basic format check (it accepts a bad key
#   line). The phone makes its own key: only the public
#   key comes here.
# Names file (#177): after every add/remove, and on sync-names,
#   ADDR=NAME lines go to WG_PEOPLE_FILE (default
#   /etc/claude-setup/wg-people, mode 644, no keys) so the
#   comms app can show who did what.
# Undo: sh manage-wireguard-peers.sh remove NAME
# Settings: WG_ENDPOINT = public address for the printed
#   Endpoint (default: the server's outside source address).
# Test hooks: WG_DIR, WG_BIN (folder of fake tools),
#   WG_TEST_NOROOT=1.
set -eu
NAMES=${WG_PEOPLE_FILE:-/etc/claude-setup/wg-people}
D=${WG_DIR:-/etc/wireguard}
[ -n "${WG_BIN:-}" ] && PATH=$WG_BIN:$PATH
IF=wg0
C=$D/$IF.conf
die() { echo "$*" >&2; exit 2; }
usage() { die "Usage: sh $0 add NAME KEY | remove NAME | list | sync-names"; }
[ $# -ge 1 ] || usage
[ "${WG_TEST_NOROOT:-}" = 1 ] || [ "$(id -u)" = 0 ] ||
  die "Needs root."
[ -r "$C" ] || die "No $C: run setup-wireguard-server.sh first."
exec 9>"$D/.peers.lock"
flock -w 10 9 || die "Another run holds $D/.peers.lock."

# Peers as lines: NAME KEY IP (name = the "# NAME" line in
# the block; a block without one is listed as "?").
peers() {
  awk '
    function out() { if (k != "") print (n == "" ? "?" : n), k, ip }
    /^\[/ { out(); p = ($0 == "[Peer]"); n = ""; k = ""; ip = ""; next }
    p && /^# / && n == "" { n = $2 }
    p && $1 == "PublicKey" { k = $3 }
    p && $1 == "AllowedIPs" { ip = $3; sub(/\/32$/, "", ip) }
    END { out() }' "$C"
}
check_name() {
  echo "$1" | grep -qxE '[a-z0-9][a-z0-9-]{0,19}' ||
    die "NAME: 1-20 of a-z 0-9 -, e.g. user2"
}
check_key() {
  case $1 in *[!A-Za-z0-9+/=]*|"") die "Not a WireGuard key." ;; esac
  case $1 in *=) ;; *) die "Not a WireGuard key (ends with =)." ;; esac
  [ ${#1} -eq 44 ] || die "Not a WireGuard key (44 chars)."
}
# Write the candidate file to a temp dir, parse it, then
# run the live change; the file moves in only after both.
commit() { # $1 = candidate file, rest = live wg command
  f=$1; shift
  wg-quick strip "$f" >/dev/null 2>&1 ||
    die "Config check failed (wg-quick strip): nothing changed."
  "$@" || die "Live change failed (wg): nothing changed."
  chmod 600 "$f"
  mv "$f" "$C"
}
# Names only, never keys; unnamed blocks ("?") left out. A
# failure here only warns: the peer change already happened.
write_names() {
  { mkdir -p "$(dirname "$NAMES")" &&
    { echo "# ADDR=NAME, written by manage-wireguard-peers.sh"
      peers | awk '$1 != "?" {print $3 "=" $1}'
    } > "$NAMES.tmp" && chmod 644 "$NAMES.tmp" &&
    mv "$NAMES.tmp" "$NAMES"; } 2>/dev/null ||
    { rm -f "$NAMES.tmp"; echo "Warning: could not write $NAMES" >&2
      return 1; }
}

cmd=$1; shift
case $cmd in
list)
  [ $# -eq 0 ] || usage
  hs=$(wg show $IF latest-handshakes 2>/dev/null || true)
  now=$(date +%s)
  printf '%-20s %-15s %s\n' NAME ADDRESS "LAST SEEN"
  peers | while read -r n k ip; do
    t=$(echo "$hs" | awk -v k="$k" '$1==k{print $2}')
    if [ -z "$t" ] || [ "$t" = 0 ]; then s=never
    else s="$(( (now - t) / 60 )) min ago"; fi
    printf '%-20s %-15s %s\n' "$n" "$ip" "$s"
  done
  ;;
add)
  [ $# -eq 2 ] || usage
  N=$1; K=$2
  check_name "$N"; check_key "$K"
  P=$(peers)
  echo "$P" | awk -v n="$N" '$1==n{f=1} END{exit !f}' &&
    die "Name $N already exists (remove it first)."
  echo "$P" | awk -v k="$K" '$2==k{f=1} END{exit !f}' &&
    die "That key is already in use."
  A=$(awk '$1=="Address"{print $3; exit}' "$C")
  NET=${A%.*}
  echo "$A" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.1/24$' ||
    die "Unexpected Address in $C: $A"
  i=3
  while echo "$P" | awk -v ip="$NET.$i" '$3==ip{f=1} END{exit !f}'; do
    i=$((i + 1))
    [ $i -le 254 ] || die "No free address left in $NET.0/24."
  done
  IP=$NET.$i
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  cp "$C" "$T/$IF.conf"
  printf '\n[Peer]\n# %s\nPublicKey = %s\nAllowedIPs = %s/32\n' \
    "$N" "$K" "$IP" >> "$T/$IF.conf"
  commit "$T/$IF.conf" wg set $IF peer "$K" allowed-ips "$IP/32"
  write_names || true
  PORT=$(awk '$1=="ListenPort"{print $3; exit}' "$C")
  # Endpoint: WG_ENDPOINT, else this server's own source address
  # for outside traffic (192.0.2.1 is a documentation address:
  # only the route is looked up, nothing is sent).
  H=${WG_ENDPOINT:-$(ip -4 route get 192.0.2.1 2>/dev/null |
    awk '{for (i = 1; i < NF; i++) if ($i == "src") print $(i + 1)}')}
  echo "OK: $N added at $IP."
  echo "For $N's WireGuard app (type as shown;"
  echo "names match the app's screens):"
  echo "  Interface"
  echo "    Addresses:   $IP/32"
  echo "    DNS servers: $NET.1"
  echo "  Peer: Public key ="
  echo "    $(cat "$D/$IF.pub" 2>/dev/null)"
  echo "    Endpoint:    ${H:-SERVER_PUBLIC_IP}:${PORT:-51820}"
  echo "    Allowed IPs: $NET.1/32"
  [ -n "$H" ] || echo "(Endpoint: use the server's public" \
    "address; set WG_ENDPOINT next time.)"
  echo "Cut off: sh $0 remove $N"
  ;;
remove)
  [ $# -eq 1 ] || usage
  N=$1; check_name "$N"
  K=$(peers | awk -v n="$N" '$1==n{print $2; exit}')
  [ -n "$K" ] || die "No peer named $N (see: list)."
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  # Drop the block whose "# NAME" line matches; a block runs
  # from its [Peer] line to the next section; blank lines
  # before a section stay with the next one.
  awk -v n="$N" '
    function flush() { if (!drop) printf "%s", buf; buf = "" }
    /^\[/ { flush(); drop = 0 }
    /^# / && $2 == n && buf ~ /^\[Peer\]\n$/ { drop = 1 }
    { buf = buf $0 "\n" }
    END { flush() }' "$C" > "$T/$IF.conf"
  commit "$T/$IF.conf" wg set $IF peer "$K" remove
  write_names || true
  echo "OK: $N removed (live now, and from $C)."
  ;;
sync-names)
  [ $# -eq 0 ] || usage
  write_names || exit 1
  echo "OK: $NAMES ($(grep -vc '^#' "$NAMES") name(s))."
  ;;
*) usage ;;
esac
