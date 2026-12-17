#!/bin/bash
# Tests check-cpu-load.sh psi_some300 column (#735).
R=$(cd "$(dirname "$0")/.." && pwd)
C=${C:-$R/modules/monitoring/health-checks/checks/check-cpu-load.sh}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
echo "1.00 2.00 3.00 1/1 1" >"$T/la"
printf 'some avg10=8 avg60=7 avg300=55.25 total=1\n' >"$T/p"
printf 'full avg10=0 avg60=0 avg300=0 total=0\n' >>"$T/p"
export LOADAVG=$T/la NPROC=2 PS_CMD=true
run() { LOAD_CSV=$T/c.csv PSI_CPU=$1 sh "$C"; }
o=$(run "$T/p"); rc=$?
[ $rc = 0 ] && ok "K1 load ok exit 0" || no "K1 $rc $o"
h=time,load1,load5,load15,cpus,claude,tests,psi_some300
[ "$(head -1 "$T/c.csv")" = "$h" ] &&
  ok "K2 header" || no "K2 $(head -1 "$T/c.csv")"
tail -1 "$T/c.csv" | grep -q ',1.00,2.00,3.00,2,0,0,55.25$' &&
  ok "K3 psi column" || no "K3 $(tail -1 "$T/c.csv")"
run "$T/missing" >/dev/null
tail -1 "$T/c.csv" | grep -q ',3.00,2,0,0,$' &&
  ok "K4 missing psi file: empty" || no "K4 $(tail -1 "$T/c.csv")"
# old 7-column file: header upgraded, old row kept
d=$(date -u +%Y-%m-%dT%H:%M:%SZ)
printf 'time,load1,load5,load15,cpus,claude,tests\n' >"$T/c.csv"
echo "$d,1,1,1,2,3,0" >>"$T/c.csv"
run "$T/p" >/dev/null
[ "$(head -1 "$T/c.csv")" = "$h" ] &&
  ok "K5 old header upgraded" || no "K5"
grep -q "^$d,1,1,1,2,3,0$" "$T/c.csv" &&
  ok "K6 old row kept" || no "K6"
[ "$(wc -l <"$T/c.csv")" = 3 ] && ok "K7 3 lines" || no "K7"
exit $fail
