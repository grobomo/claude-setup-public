#!/bin/bash
# Test check-cloud-cert-expiry.sh with short-lived throwaway certs and
# a fake board. No root, no network.
set -euo pipefail
S=$(cd "$(dirname "$0")/.." && pwd)/check-cloud-cert-expiry.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
cat > "$T/board" <<B
#!/bin/bash
echo "\$*" >> "$T/calls"
B
chmod +x "$T/board"
export BOARD_CMD=$T/board CLOUD_CERT_STATE=$T/state
mk() { # days -> cert file
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 \
    -nodes -keyout "$T/k" -out "$T/$1.crt" -subj /CN=t -days "$1" 2>/dev/null
}
mk 60; mk 5
run() { "$S" "$@" >"$T/out" 2>&1 || return $?; }

run "$T/60.crt" || fail "60-day cert should pass"
[ ! -e "$T/calls" ] || fail "60-day cert raised a card"

rc=0; run "$T/5.crt" || rc=$?
[ "$rc" = 1 ] || fail "5-day cert: exit $rc, want 1"
[ "$(wc -l < "$T/calls")" = 1 ] || fail "want one card"
grep -q -- '--label P1' "$T/calls" || fail "card is not P1"

rc=0; run "$T/5.crt" || rc=$?
[ "$rc" = 1 ] || fail "repeat exit $rc"
[ "$(wc -l < "$T/calls")" = 1 ] || fail "repeat made a second card"

rc=0; run "$T/missing.crt" || rc=$?
[ "$rc" = 1 ] || fail "missing cert exit $rc"
[ "$(wc -l < "$T/calls")" = 2 ] || fail "missing cert: no card"

CLOUD_CERT_DAYS=90 CLOUD_CERT_STATE=$T/s2 run "$T/60.crt" && fail "90-day threshold should alarm"
echo "ok: all check-cloud-cert-expiry checks"
