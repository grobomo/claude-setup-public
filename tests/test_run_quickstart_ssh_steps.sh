#!/usr/bin/env bash
# #3826: tools/run-quickstart-ssh-steps runs the quickstart step 3 to 7 boxes against a
# local sshd container. Skips (exit 0, says so) when rootless podman does not work here.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$D/tools/run-quickstart-ssh-steps
bash -n "$T" || { echo "FAIL syntax"; exit 1; }
if ! podman info >/dev/null 2>&1; then echo "SKIP: rootless podman does not work here"; exit 0; fi
fail=0
ck() { if [ "$1" = ok ]; then echo "ok $2"; else echo "FAIL $2"; fail=1; fi; }
B=$(podman ps -aq --filter name=qs-sshd- | sort)
O=$(mktemp); trap 'rm -f "$O"' EXIT

timeout 300 "$T" >"$O" 2>&1; rc=$?
[ $rc = 0 ] && grep -q 'Number of key(s) added: 1' "$O" && grep -q 'PRETTY_NAME=.*AlmaLinux 10' "$O" && ck ok "good run exits 0 with key added and AlmaLinux 10" || { ck no "good run (rc=$rc)"; tail -15 "$O"; }

timeout 300 "$T" --wrong-password >"$O" 2>&1; rc=$?
[ $rc = 1 ] && grep -q 'FAIL step 6' "$O" && ck ok "wrong password exits 1 and names step 6" || { ck no "wrong password (rc=$rc)"; tail -15 "$O"; }

QS_SSHD_EXPECT='AlmaLinux 99' timeout 300 "$T" >"$O" 2>&1; rc=$?
[ $rc = 1 ] && grep -q 'FAIL step 7' "$O" && ck ok "wrong OS name exits 1 and names step 7" || { ck no "wrong OS name (rc=$rc)"; tail -15 "$O"; }

[ "$(podman ps -aq --filter name=qs-sshd- | sort)" = "$B" ] && ck ok "no container left behind" || ck no "container left behind"
exit $fail
