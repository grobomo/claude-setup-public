#!/usr/bin/env bash
# Tests error-tick-report --check (#1709).
set -u
T=$(dirname "$0")/../tools/error-tick-report
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
N=100000
f=0
ok() { echo "ok - $1"; }
bad() { echo "FAIL - $1"; f=1; }
printf '{"t":%s,"w":"a","state":"ok","why":"x"}\n' $((N-3000)) >"$D/ok"
printf '{"t":%s,"w":"a","state":"error","why":"git push failed"}\n{"t":%s,"w":"a","state":"ok","why":"x"}\n' \
  $((N-3000)) $((N-2700)) >"$D/bad"
if "$T" --check --hours 1 --now $N --file "$D/ok" >/dev/null; then
  ok "0 error rows pass"; else bad "0 error rows pass"; fi
out=$("$T" --check --hours 1 --now $N --file "$D/bad"); rc=$?
[ $rc -eq 1 ] && ok "5 min fails" || bad "5 min fails (rc $rc)"
echo "$out" | grep -q "top cause: git push failed" && ok "names cause" || bad "names cause"
"$T" --check --hours 1 --max-min-per-hour 6 --now $N --file "$D/bad" >/dev/null \
  && ok "limit 6 passes" || bad "limit 6 passes"
exit $f
