#!/bin/sh
# snapshot-wireguard-handshakes.sh: root side of the VPN login
# alert (#169, wiki/plans/vpn-login-alert.md). Run as root by
# wg-handshakes-snapshot.timer every minute. Writes the output of
# `wg show IF latest-handshakes` (public keys + unix times, no
# secrets) to OUT, mode 0640, group GROUP, atomically (temp file
# + rename). On error the old file stays and the exit is 1.
# Settings (env): WG_IF (wg0), OUT (/run/wg-handshakes/latest),
#   GROUP (required: the group that may read it), WG (wg).
set -eu
IF=${WG_IF:-wg0}
OUT=${OUT:-/run/wg-handshakes/latest}
WG=${WG:-wg}
[ -n "${GROUP:-}" ] || { echo "set GROUP" >&2; exit 2; }
dir=$(dirname "$OUT")
tmp=$(mktemp "$dir/.latest.XXXXXX")
trap 'rm -f "$tmp"' EXIT
if ! "$WG" show "$IF" latest-handshakes > "$tmp"; then
  echo "wg show $IF failed; old snapshot kept" >&2
  exit 1
fi
chgrp "$GROUP" "$tmp"
chmod 0640 "$tmp"
mv -f "$tmp" "$OUT"
trap - EXIT
