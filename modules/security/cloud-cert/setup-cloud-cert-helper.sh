#!/bin/bash
# setup-cloud-cert-helper.sh: make the cloud-cert helper user, the
# key dir and the socket service (#1386, part 1 of #1359; plan
# wiki/plans/cloud-credentials.md 0.5).
#   setup-cloud-cert-helper.sh           # root: set up (idempotent)
#   setup-cloud-cert-helper.sh --check   # any user: verify
# Root rules: no env or test hooks (fixed paths, fixed names), every
# path it writes is refused if a symlink, and nothing in a user home
# is touched. Needs a gsu review before it runs (#1386).
# Makes: user cloud-cert (nologin, no home); /etc/cloud-cert mode 700
# owned by it; /usr/local/lib/cloud-cert/helper.py (root-owned copy);
# units cloud-cert-helper.socket (systemd owns the socket, so no
# chown) and .service; socket /run/cloud-cert/helper.sock
# (660, group of the user who ran sudo, normally claude).
# Exit: 0 ok, 1 refused or check failed, 2 usage.
set -euo pipefail
U=cloud-cert
D=/etc/cloud-cert
LIB=/usr/local/lib/cloud-cert
UNIT=/etc/systemd/system/cloud-cert-helper.service
SUNIT=/etc/systemd/system/cloud-cert-helper.socket
SOCK=/run/cloud-cert/helper.sock
HERE=$(cd "$(dirname "$0")" && pwd -P)
die() { echo "REFUSED: $*" >&2; exit 1; }

check() {
  local bad=0 m
  id "$U" >/dev/null 2>&1 || { echo "FAIL no user $U"; bad=1; }
  [ "$(getent passwd "$U" | cut -d: -f7)" = /usr/sbin/nologin ] ||
    { echo "FAIL $U shell is not nologin"; bad=1; }
  m=$(stat -c '%a %U' "$D" 2>/dev/null || true)
  [ "$m" = "700 $U" ] || { echo "FAIL $D is '$m', want '700 $U'"; bad=1; }
  if [ "$(id -u)" != 0 ] && [ "$(id -un)" != "$U" ]; then
    # the point of the helper: this user cannot read the key
    if cat "$D/leaf.key" >/dev/null 2>&1; then
      echo "FAIL $(id -un) can read $D/leaf.key"; bad=1
    fi
    if ls "$D" >/dev/null 2>&1; then
      echo "FAIL $(id -un) can list $D"; bad=1
    fi
  fi
  [ -S "$SOCK" ] || { echo "FAIL no socket $SOCK"; bad=1; }
  [ $bad = 0 ] && echo "OK cloud-cert helper"
  return $bad
}

if [ "${1:-}" = --check ]; then check; exit $?; fi
[ $# -eq 0 ] || { echo "usage: $0 [--check]" >&2; exit 2; }
[ "$(id -u)" = 0 ] || die "run as root (gsu), or use --check"
if [ -z "${SUDO_USER:-}" ] || [ "$SUDO_USER" = root ]; then
  die "run through sudo so the socket group is known"
fi
[ "$SUDO_USER" != "$U" ] || die "SUDO_USER must not be $U"
G=$(id -gn "$SUDO_USER")
for p in "$D" "$LIB" "$UNIT" "$SUNIT" /run/cloud-cert; do
  [ ! -L "$p" ] || die "$p is a symlink"
done
if [ -L "$HERE/cloud-cert-helper.py" ] || [ ! -f "$HERE/cloud-cert-helper.py" ]; then
  die "helper source missing or a symlink"
fi

id "$U" >/dev/null 2>&1 ||
  useradd --system --no-create-home --home-dir /nonexistent \
    --shell /usr/sbin/nologin "$U"
[ ! -e "$D" ] || [ -d "$D" ] || die "$D is not a directory"
install -d -o "$U" -g "$U" -m 700 "$D"
chown "$U:$U" "$D"; chmod 700 "$D"
install -d -o root -g root -m 755 "$LIB"
install -o root -g root -m 755 "$HERE/cloud-cert-helper.py" "$LIB/helper.py"
cat >"$UNIT.tmp" <<UNITEOF
[Unit]
Description=cloud-cert helper (holds the leaf key; #1386)
Requires=cloud-cert-helper.socket
After=cloud-cert-helper.socket
[Service]
User=$U
ExecStart=/usr/bin/python3 -I $LIB/helper.py $SOCK $D
Restart=on-failure
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
ReadOnlyPaths=$D
[Install]
WantedBy=multi-user.target
UNITEOF
mv -f "$UNIT.tmp" "$UNIT"
chmod 644 "$UNIT"
cat >"$SUNIT.tmp" <<SOCKEOF
[Unit]
Description=cloud-cert helper socket (#1386)
[Socket]
ListenStream=$SOCK
SocketUser=root
SocketGroup=$G
SocketMode=0660
DirectoryMode=0755
[Install]
WantedBy=sockets.target
SOCKEOF
mv -f "$SUNIT.tmp" "$SUNIT"
chmod 644 "$SUNIT"
systemctl daemon-reload
systemctl enable --now cloud-cert-helper.socket
check
