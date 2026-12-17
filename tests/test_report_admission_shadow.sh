#!/bin/bash
# Tests tools/report-admission-shadow (#815) with a fixture history.
# shellcheck disable=SC2015
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
T=${TOOL:-$here/tools/report-admission-shadow}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
has() { [[ $2 == *"$3"* ]] && ok "$1" || no "$1: [$2] lacks [$3]"; }
NOW=2000000
H=$tmp/h.jsonl
export ROUTE_HISTORY=$H
# row TIME ALLOW RUNNING REASON
row() { printf '{"kind":"admission-shadow","time":%s,"allow":%s,"running":%s,"queued":2,"reason":"%s"}\n' "$@" >> "$H"; }
oom() { printf '{"kind":"oom-kill","time":%s,"card":%s,"worker":"w"}\n' "$@" >> "$H"; }
mem() { printf '{"kind":"memory-pressure","time":%s,"avail_mb":%s}\n' "$@" >> "$H"; }
run() { "$T" --now $NOW "$@"; }

out=$(ROUTE_HISTORY=$tmp/none run); has S0 "$out" "no history file"
echo '{"kind":"other","time":1999000}' > "$H"; echo 'junk' >> "$H"
out=$(run); has S1 "$out" "rows 0"; has S1b "$out" "NOT ready: no rows"

# 10 rows; start after row at 1999100 (held: ram), one at 1999300 (allowed)
: > "$H"
row 1999000 true 0 "ok: ram 900 MB"
row 1999100 false 1 "ram: 120 MB free after reserve"
row 1999200 false 2 "ram: 90 MB free after reserve"
row 1999300 true 1 "ok: ram 800 MB"
row 1999400 false 2 "count: running 2 >= 2"
row 1999500 false 2 "count: running 2 >= 2"
row 1999600 false 2 "no work: none"
row 1000 false 0 "old: outside window"
mem 1999050 700   # older than the 1999100 hold, within 360 s
mem 1999090 333   # newest at or before it
mem 1999150 111   # after it: must not be used
out=$(run)
has S2 "$out" "rows 7: allow 2, hold 5"
has S3 "$out" "    2 count"
has S4 "$out" "Real starts 3, gate held 1"
has S5 "$out" "free 333 MB"
has S5a "$out" "rows 7: allow 2, hold 5"
has S5b "$out" "OOM kills (exit 137): 0"
has S5c "$out" "NOT ready: held 1/3 starts"
[[ -z $(printf '%s\n' "$out" | awk 'length>38') ]] && ok W38 || no "W38: line too wide"
# memory row too old (> 360 s) or missing: print ?
: > "$H"
mem 1999000 500
row 1999300 true 0 "ok"
row 1999400 false 1 "ram: 50 MB free"
row 1999450 true 2 "ok"
out=$(run); has M1 "$out" "free ? MB"
mem 1999390 250
out=$(run); has M2 "$out" "free 250 MB"
: > "$H"
row 1999000 true 0 "ok: ram 900 MB"
row 1999100 false 0 "ram: 120 MB free after reserve"
row 1999150 true 1 "ok"
out=$(run); has M3 "$out" "free ? MB"
# rebuild the main fixture for the next sections
: > "$H"
row 1999000 true 0 "ok: ram 900 MB"
row 1999100 false 1 "ram: 120 MB free after reserve"
row 1999200 false 2 "ram: 90 MB free after reserve"
row 1999300 true 1 "ok: ram 800 MB"
row 1999400 false 2 "count: running 2 >= 2"
row 1999500 false 2 "count: running 2 >= 2"
row 1999600 false 2 "no work: none"
out=$(run --hours 0.01); has S6 "$out" "rows 0"

# OOM sections
oom 1999650 77
out=$(run); has O1 "$out" "OOM kills (exit 137): 1"
has O2 "$out" "#77 gate held"
oom 1999320 78   # row before it: allowed
out=$(run); has O3 "$out" "#78 gate ALLOWED"
has O4 "$out" "NOT ready: 1 OOM the gate allows"
oom 1990000 79   # no shadow row within 10 min
out=$(run); has O5 "$out" "#79 no shadow row"

# Verdict: ready needs few holds on starts and no bad OOM
: > "$H"
for i in 1 2 3 4 5 6; do
  row $((1999000+i*100)) true $((i%2)) "ok: ram 900 MB"
done
out=$(run); has V1 "$out" "READY to enforce: held 0/2 starts"
row 1999700 false 0 "ram: 10 MB free"
row 1999800 false 1 "ram: 10 MB free"
out=$(run); has V2 "$out" "NOT ready: held 1/"
: > "$H"
for i in 1 2 3 4 5 6; do row $((1999000+i*100)) true $((i%2)) "failsafe: no psi"; done
out=$(run); has V3 "$out" "NOT ready: 6 failsafe rows"
: > "$H"; row 1999000 true 0 "ok"; row 1999100 true 0 "ok"
out=$(run); has V4 "$out" "NOT ready: no real starts seen"

# #912: --by-reason and --what-if. 5 held starts: settle 120 s and 10 s,
# learned ceiling, psi 12, ram 100 MB (est 450); each start = a hold row
# at running 0 then a row at running 1, then back to 0.
: > "$H"
t=1999000
for r in "settle: 120s since last start" "settle: 10s since last start" \
         "learned ceiling 1: running 1" "psi full avg60 12 >= 10" \
         "ram: 100 MB free after reserve and ramp-up < 450"; do
  mem $((t-5)) 1660
  row $t false 0 "$r"; row $((t+10)) true 1 "ok"; t=$((t+20))
  row $t true 0 "ok"; t=$((t+20))
done
out=$(run --by-reason)
has R1 "$out" "Held starts by reason"
has R2 "$out" "settle"
has R3 "$out" "  settle          2  1660  1660"
has R4 "$out" "  ram             1"
[[ -z $(printf '%s\n' "$out" | awk 'length>38') ]] && ok R5 || no "R5: line too wide"
out=$(run --what-if settle=60); has W1 "$out" "held 4/5 starts"
out=$(run --what-if settle=5); has W2 "$out" "held 5/5 starts"
out=$(run --what-if psi_max=15); has W3 "$out" "held 4/5 starts"
out=$(run --what-if estimate=90); has W4 "$out" "held 4/5 starts"
out=$(run --what-if reserve=0); has W5 "$out" "held 5/5 starts"
out=$(run --what-if reserve=0,estimate=400); has W6 "$out" "held 4/5 starts"
out=$(run --what-if settle=60,psi_max=15,estimate=90); has W7 "$out" "held 2/5 starts"
[[ -z $(printf '%s\n' "$out" | awk 'length>38') ]] && ok W8 || no "W8: line too wide"
out=$(run --what-if bogus=1 2>&1); has W9 "$out" "unknown rule"

# #945: swap-in holds with and without a logged PSI some number.
# 3 swap-in holds: logged some 3.0, logged some 0.5, old row without
# a number but a memory row with psi some 2.0 (and one with none -> kept).
: > "$H"
t=1999000
for r in "swap-in 900 pages/min >= 200 with psi some avg60 3 >= 1" \
         "swap-in 900 pages/min >= 200 with psi some avg60 0.5 >= 0.4" \
         "swap-in 900 pages/min >= 200" \
         "swap-in 900 pages/min >= 200"; do
  mem $((t-5)) 1660
  [ $t -eq 1999080 ] && \
    printf '{"kind":"memory-pressure","time":%s,"avail_mb":1600,"psi":{"some":{"avg60":2.0}}}\n' $((t-4)) >> "$H"
  row $t false 0 "$r"; row $((t+10)) true 1 "ok"; t=$((t+20))
  row $t true 0 "ok"; t=$((t+20))
done
out=$(run --by-reason)
has P1 "$out" "swapin"
out=$(run --what-if swapin_psi_min=1); has P2 "$out" "held 3/4 starts"
out=$(run --what-if swapin_psi_min=5); has P3 "$out" "held 1/4 starts"
has P4 "$out" "Held after what-if"
[[ -z $(printf '%s\n' "$out" | awk 'length>38') ]] && ok P5 || no "P5: line too wide"

# #735: rule "cpu" parsed, named, and moved by --what-if
out=$(python3 -I - "$T" <<'PY'
import sys, importlib.machinery as m
r = m.SourceFileLoader("ras", sys.argv[1]).load_module()
why = "cpu: psi some avg300 65.2 >= 60"
print(r.parse_hold(why), r.short(why))
print(r.still_held(why, {}), r.still_held(why, r.parse_what_if("cpu_psi_max=70")))
PY
)
has C1 "$out" "('cpu', 65.2, 60.0) cpu"
has C2 "$out" "True False"

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
