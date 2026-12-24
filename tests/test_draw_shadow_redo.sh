#!/bin/sh
# shellcheck disable=SC2015  # ok() never fails
# Tests for tools/draw-shadow-redo (#107). Temp seed and log.
D=$(cd "$(dirname "$0")/.." && pwd)
G=${1:-$D/tools/draw-shadow-redo}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export SHADOW_SEED="$T/seed" SHADOW_LOG="$T/log"
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
a=$(python3 "$G" 7); b=$(python3 "$G" 7)
[ "$a" = "$b" ] && ok "same card, same draw" || no "redraw ($a/$b)"
m=$(stat -c %a "$T/seed")
[ "$m" = 600 ] && ok "seed mode 600" || no "mode $m"
grep -q "$(cat "$T/seed")" "$T/log" && no "seed in log" || ok "log has no seed"
[ "$(wc -l < "$T/log")" = 2 ] && ok "each draw logged" || no "log lines"
SHADOW_RATE=1 python3 "$G" 3 >/dev/null; rc=$?
[ $rc = 0 ] && ok "rate 1 -> redo, exit 0" || no "rate1 ($rc)"
# Fixed seed: same count every run (#2672).
printf 'fixed-test-seed\n' > "$T/seed"; chmod 600 "$T/seed"
n=0; for i in $(seq 200); do python3 "$G" "$i" >/dev/null && n=$((n+1)); done
[ $n -ge 2 ] && [ $n -le 25 ] && ok "1 in 20: $n of 200" || no "rate ($n/200)"
[ $n = 11 ] && ok "fixed seed: exactly 11" || no "fixed seed count ($n)"
python3 "$G" x >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "bad arg -> 2" || no "bad arg ($rc)"
SHADOW_RATE=0 python3 "$G" 3 >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "rate 0 -> 2" || no "rate0 ($rc)"
exit $fail
