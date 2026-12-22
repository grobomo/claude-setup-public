#!/bin/sh
# check-hub-socket.sh (#1983): after install-hub.sh, as root. The
# hub is active, a group member reaches /health over the socket, and
# a non-member (nobody) is refused. Usage: sh check-hub-socket.sh USER
set -eu
U=${1:-}
case $U in ""|*[!a-z0-9_-]*) echo "Usage: $0 USER" >&2; exit 2;; esac
[ "$(id -u)" = 0 ] || { echo "Run as root." >&2; exit 1; }
SOCK=/run/claude-hub/hub.sock
P='import socket,sys
s=socket.socket(socket.AF_UNIX)
s.connect(sys.argv[1])
s.sendall(b"GET /health HTTP/1.0\r\n\r\n")
print(s.recv(64).split()[1].decode())'
systemctl is-active --quiet claude-hub.service || { echo "FAIL: claude-hub not active" >&2; exit 1; }
st=$(runuser -u "$U" -- python3 -I -c "$P" "$SOCK" 2>&1) || true
[ "$st" = 200 ] || { echo "FAIL: member $U got: $st" >&2; exit 1; }
if runuser -u nobody -- python3 -I -c "$P" "$SOCK" >/dev/null 2>&1; then
  echo "FAIL: nobody could connect" >&2; exit 1
fi
echo "ok: hub socket check"
