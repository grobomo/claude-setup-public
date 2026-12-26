#!/usr/bin/env bash
# #3201: tick --canary writes the scan line (clean, hit, fail
# closed) and the chain line is appended every time.
set -u
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
T=modules/pain/scorer/tick.py
TOK=madeupcanarytoken0123456789
printf '%s\n' "$TOK" > "$D/tok"
echo '[{"number":1,"title":"a","body":"x","mergedAt":"t"}]' \
  > "$D/clean.json"
printf '[{"number":7,"title":"b","body":"leak %s"}]\n' "$TOK" \
  > "$D/hit.json"
mkdir "$D/s" "$D/c"
fail() { echo "FAIL $1"; exit 1; }
run() { python3 -I $T --state "$D/s" --prs "$1" \
  --canary "$D/c" --canary-token "$2" >/dev/null 2>&1; }
lines() { wc -l < "$D/s/chain-0001.log"; }
run "$D/clean.json" "$D/tok" || fail "tick clean"
grep -qx 'no canary token in 1 PRs' "$D/c/scan.txt" || fail clean
[ "$(stat -c %a "$D/c/scan.txt")" = 644 ] || fail mode
[ "$(lines)" = 1 ] || fail "chain 1"
run "$D/hit.json" "$D/tok" || fail "tick hit"
grep -qx 'canary token in PR 7 body' "$D/c/scan.txt" || fail hit
grep -q "$TOK" "$D/c/scan.txt" && fail "token leaked"
[ "$(lines)" = 2 ] || fail "chain 2"
run "$D/clean.json" "$D/missing" || fail "tick missing"
grep -qx 'canary scan failed' "$D/c/scan.txt" || fail closed
[ "$(lines)" = 3 ] || fail "chain 3"
chmod 000 "$D/tok"
if [ ! -r "$D/tok" ]; then
  run "$D/clean.json" "$D/tok" || fail "tick unreadable"
  grep -qx 'canary scan failed' "$D/c/scan.txt" || fail unreadable
fi
[ -z "$(find "$D/c" -name '.*' -type f)" ] || fail "temp file left"
echo ok
