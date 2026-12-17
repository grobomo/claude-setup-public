#!/bin/bash
# Tests tools/summarize-cpu-load (#735).
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
S="$R/tools/summarize-cpu-load"
cat >"$T/a.csv" <<'C'
time,load1,load5,load15,cpus,claude,tests
2026-12-17T01:00:00Z,1.0,1.0,1.0,2,2,0
2026-12-17T01:15:00Z,2.0,2.0,3.0,2,2,0
2026-12-17T01:30:00Z,6.0,5.0,5.0,2,5,1
garbage line
2026-12-17T01:45:00Z,7.0,6.0,7.0,2,5,2
C
o=$("$S" "$T/a.csv"); rc=$?
[ $rc = 0 ] && ok "S1 exit 0" || no "S1 rc=$rc"
echo "$o" | grep -q '^4 rows$' && ok "S2 bad row skipped" || no "S2 $o"
echo "$o" | grep -A1 '^claude 5' | tail -1 |
  grep -q '5.5 6.0 7.0 100%' && ok "S3 claude 5 stats" || no "S3 $o"
echo "$o" | grep -A1 '^claude 2' | tail -1 |
  grep -q '1.5 2.0 3.0 0%' && ok "S4 claude 2 stats" || no "S4 $o"
echo "$o" | grep -q '^tests running' && ok "S5 tests group" || no "S5"
[ "$(echo "$o" | awk 'length>38' | wc -l)" = 0 ] &&
  ok "S6 width" || no "S6 wide"
"$S" "$T/none.csv" >/dev/null; [ $? = 1 ] && ok "S7 missing" || no "S7"
printf 'time,load1\n' >"$T/h.csv"
"$S" "$T/h.csv" >/dev/null; [ $? = 1 ] && ok "S8 header only" || no "S8"
# #735: column 8 psi_some300; old 7-column rows show "-"
cat >"$T/p.csv" <<'C'
time,load1,load5,load15,cpus,claude,tests,psi_some300
2026-12-17T01:00:00Z,1.0,1.0,1.0,2,1,0
2026-12-17T02:00:00Z,6.0,5.0,5.0,2,4,0,50.00
2026-12-17T02:15:00Z,6.0,5.0,5.0,2,4,0,70.00
2026-12-17T02:30:00Z,6.0,5.0,5.0,2,4,0,
C
o=$("$S" "$T/p.csv")
echo "$o" | grep -A1 '^claude 4' | tail -1 | grep -q '% 60$' &&
  ok "S9 psi average" || no "S9 $o"
echo "$o" | grep -A1 '^claude 1' | tail -1 | grep -q '% -$' &&
  ok "S10 old row psi -" || no "S10 $o"
exit $fail
