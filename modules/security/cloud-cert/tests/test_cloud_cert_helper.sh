#!/bin/bash
# Tests cloud-cert-helper.py and setup-cloud-cert-helper.sh (#1386).
# No root: the daemon runs on a temp socket; the setup script is only
# checked for its refusals (it never runs as root here).
M=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d /tmp/cloudcert-helper.XXXXXX)
trap 'kill $P 2>/dev/null; rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
ask() { python3 -I -c '
import socket, sys
s = socket.socket(socket.AF_UNIX); s.settimeout(5)
s.connect(sys.argv[1]); s.sendall(sys.argv[2].encode())
print(s.recv(4096).decode().strip())' "$S" "$1"; }

mkdir -m 700 "$T/d"
S=$T/h.sock
touch "$S"   # stale file: the daemon must replace it
python3 -I "$M/cloud-cert-helper.py" "$S" "$T/d" &
P=$!
for _ in $(seq 50); do [ -S "$S" ] && break; sleep 0.1; done
[ -S "$S" ] && ok "socket created over a stale file" || bad "no socket"
[ "$(stat -c %a "$S")" = 660 ] && ok "socket mode 660" || bad "socket mode"
[ "$(ask ping)" = pong ] && ok "ping" || bad "ping"
[ "$(ask status)" = no-cert ] && ok "no cert -> no-cert" || bad "no-cert"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
  -keyout "$T/d/leaf.key" -out "$T/d/leaf.crt" -days 2 -subj /CN=t-leaf \
  >/dev/null 2>&1
out=$(ask status)
case $out in *CN*t-leaf*notAfter=*) ok "status shows subject and expiry" ;;
  *) bad "status: $out" ;; esac
case $out in *PRIVATE*|*BEGIN*) bad "status leaks key" ;; *) ok "no key bytes" ;; esac
case $(ask "cat leaf.key") in "error unknown command") ok "unknown refused" ;;
  *) bad "unknown command" ;; esac
rm -f "$T/d/leaf.crt"; ln -s /etc/hostname "$T/d/leaf.crt"
[ "$(ask status)" = no-cert ] && ok "symlinked cert ignored" || bad "symlink cert"

"$M/setup-cloud-cert-helper.sh" >"$T/o" 2>&1; rc=$?
[ $rc = 1 ] && grep -q "run as root" "$T/o" && ok "setup refuses non-root" || bad "setup non-root rc=$rc"
"$M/setup-cloud-cert-helper.sh" extra >"$T/o" 2>&1; rc=$?
[ $rc = 2 ] && ok "bad usage exit 2" || bad "usage rc=$rc"
"$M/setup-cloud-cert-helper.sh" --check >"$T/o" 2>&1; rc=$?
if id cloud-cert >/dev/null 2>&1; then ok "check ran on a set-up host (rc=$rc)"
else [ $rc = 1 ] && grep -q "FAIL no user" "$T/o" && ok "check fails before setup" || bad "check before setup"; fi
shellcheck "$M/setup-cloud-cert-helper.sh" >/dev/null 2>&1 && ok shellcheck || bad shellcheck
[ $fail = 0 ] && echo "ok: all cloud-cert-helper checks"
exit $fail
