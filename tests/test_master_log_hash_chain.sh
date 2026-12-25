#!/bin/bash
# shellcheck disable=SC2086,SC2015
# Test the master-log hash chain and verify (#2907).
# Throwaway dir only, never the real log.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export MASTER_LOG_DIR=$T/d MASTER_LOG_JOURNAL=0
unset MASTER_LOG_OFF MASTER_LOG_NOW MASTER_LOG_MAX_BYTES
ML=tools/master-log
L=$T/d/master.jsonl
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
fill() {
  rm -rf "$T/d"
  for i in $(seq 1 "$1"); do
    $ML add jobs k$i 1 s$i "m$i"
  done
}
# expect_fail NAME SEQ [FILE]: verify exits 1 naming SEQ
expect_fail() {
  local out rc
  out=$($ML verify $3 2>&1); rc=$?
  if [ $rc = 1 ] && grep -q "seq $2:" <<<"$out"; then
    ok "$1 ($out)"
  else bad "$1: rc=$rc out=$out"; fi
}

# 1 clean log verifies, first prev is start
fill 5
if $ML verify >/dev/null; then ok "clean verifies"
else bad "clean log failed verify"; fi
grep -q '"prev":"start"' <(head -1 "$L") && ok "first prev start" || bad "first prev"
p2=$(sed -n 2p "$L" | python3 -I -c 'import json,sys;print(json.load(sys.stdin)["prev"])')
h1=$(head -1 "$L" | tr -d '\n' | sha256sum | cut -c1-64)
[ "$p2" = "$h1" ] && ok "prev is sha256 of raw line" || bad "prev $p2 != $h1"

# 2 edited middle line: chain breaks at the next seq
fill 5
sed -i '3s/"m3"/"mX"/' "$L"
expect_fail "edited seq 3" 4

# 3 deleted middle line
fill 5
sed -i '3d' "$L"
expect_fail "deleted seq 3" 4

# 4 edited last line: caught against the state
fill 5
sed -i '5s/"m5"/"mX"/' "$L"
expect_fail "edited last line" 5

# 5 FILE argument: copy of an edited log
fill 4
cp "$L" "$T/copy"
sed -i '2s/"m2"/"mX"/' "$T/copy"
expect_fail "verify FILE" 3 "$T/copy"

# 6 rotation: first line of new file hashes last of .1
rm -rf "$T/d"
export MASTER_LOG_MAX_BYTES=400
for i in $(seq 1 8); do $ML add jobs r$i 1 s$i "m$i"; done
unset MASTER_LOG_MAX_BYTES
if [ -f "$L.1" ] && $ML verify >/dev/null; then
  ok "chain survives rotation"
else bad "rotation: $($ML verify 2>&1)"; fi
lastrot=$(tail -1 "$L.1" | tr -d '\n' | sha256sum | cut -c1-64)
grep -q "\"prev\":\"$lastrot\"" <(head -1 "$L") && ok "links to .1" || bad "no link to .1"

# 7 lost state: prev comes from the file tail
fill 3
rm -f "$T/d/master.state"
$ML add jobs k9 1 s9 m9
$ML verify >/dev/null && ok "lost state still chains" || bad "lost state: $($ML verify 2>&1)"

# 8 concurrent writers: unbroken chain, no gaps
rm -rf "$T/d"
export MASTER_LOG_LOCK_TIMEOUT=10
for w in 1 2 3 4; do
  ( for i in $(seq 1 10); do $ML add w$w k$i 1 s$i m; done ) &
done
wait
n=$(wc -l <"$L")
[ "$n" = 40 ] && ok "40 lines" || bad "lines $n"
$ML verify >/dev/null && ok "concurrent chain unbroken" || bad "concurrent: $($ML verify 2>&1)"

# 9 legacy lines with no prev before the chain
rm -rf "$T/d"; mkdir -p "$T/d"
echo '{"seq":1,"kind":"old"}' >"$L"
$ML add jobs new 1 s m
$ML verify >/dev/null && ok "legacy prefix ok" || bad "legacy: $($ML verify 2>&1)"

[ $fail = 0 ] && echo "ALL PASS" || exit 1
