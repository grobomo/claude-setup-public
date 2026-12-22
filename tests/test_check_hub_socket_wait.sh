#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# tests/live/check-hub-socket.sh waits for the socket (#2011). Stubs
# id, systemctl and runuser on PATH; a real unix socket server that
# starts late, or never.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$T"' EXIT
B=$T/bin; mkdir "$B"
printf '#!/bin/sh\necho 0\n' > "$B/id"
printf '#!/bin/sh\nexit 0\n' > "$B/systemctl"
# runuser -u USER -- CMD...: run CMD; "nobody" is refused
printf '#!/bin/sh\n[ "$2" = nobody ] && exit 1\nshift 3\nexec "$@"\n' > "$B/runuser"
chmod +x "$B"/*
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
SRV='import socket,sys,time,os
time.sleep(float(sys.argv[2]))
s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.listen(2)
while True:
    c,_=s.accept(); c.recv(64); c.sendall(b"HTTP/1.0 200 OK\r\n\r\n"); c.close()'
run() { PATH=$B:$PATH HUB_CHECK_SOCK=$1 HUB_CHECK_WAIT=$2 sh "$D/tests/live/check-hub-socket.sh" claude 2>&1; }
python3 -I -c "$SRV" "$T/late.sock" 2 & 
out=$(run "$T/late.sock" 15); rc=$?
ok "socket appearing after 2 s passes (rc $rc)" '[ $rc = 0 ] && echo "$out" | grep -q "^ok: hub socket check"'
out=$(run "$T/never.sock" 1); rc=$?
ok "no socket: FAIL line, exit 1 (rc $rc)" '[ $rc = 1 ] && echo "$out" | grep -q "^FAIL: no socket after 1 s"'
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
