#!/bin/bash
# #1412: tools/silent-watch prints one early line for a run that writes
# nothing, none for a run that keeps writing; end_cause carries it.
# SW=path overrides the tool (mutations).
ROOT=$(cd "$(dirname "$0")/.." && pwd)
SW=${SW:-$ROOT/tools/silent-watch}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1 (out: $out)"; fail=$((fail+1)); fi; }
export SILENT_WATCH_DIR=$T/proj SILENT_WATCH_TICK=1 SILENT_WATCH_SECS=3
mkdir -p "$T/proj"

sleep 8 & p=$!
out=$("$SW" $p 10 2>&1 >/dev/null)
check "silent run: one early line" '[ "$(echo "$out" | grep -c "^silent-watch: no claude activity")" = 1 ]'
wait $p

sleep 7 & p=$!
( for _ in 1 2 3 4 5 6; do echo x >>"$T/proj/s.jsonl"; sleep 1; done ) &
out=$("$SW" $p 10 2>&1 >/dev/null)
check "busy run: no line" '[ -z "$out" ]'
wait

sleep 1 & p=$!
out=$("$SW" $p 10 2>&1 >/dev/null)
check "short run: no line, exits" '[ -z "$out" ]'
wait
# #2355: the run ends during the last sleep, just before the limit:
# no line. A fake kill lets the run "end" exactly while sleeping.
# BASH_ENV loads a kill that says "alive" 5 times, then "gone": with
# tick 1 and limit 3 the 6th call is the check after the last sleep.
printf 'kill() { c=$(cat %s 2>/dev/null || echo 0); echo $((c+1)) >%s; [ "$c" -lt 5 ]; }\n' "$T/kills" "$T/kills" >"$T/fakekill"
out=$(BASH_ENV=$T/fakekill "$SW" 1 10 2>&1 >/dev/null)
check "run ends during last sleep: no line" '[ -z "$out" ]'
out=$("$SW" x 1 2>&1); check "bad args: usage, rc 2" '[ $? -eq 2 ] || echo "$out" | grep -q usage'

# the router note carries the line
export ROUTE_OUT=$T/out; mkdir -p "$ROUTE_OUT"
printf '' >"$ROUTE_OUT/9.out"
printf 'x\nsilent-watch: no claude activity for 10 min (run 5 still alive)\n' >"$ROUTE_OUT/9.err"
out=$(python3 -I - "$ROOT/tools/route-cards-to-workers" <<'PY'
import sys, importlib.machinery as m, importlib.util as u
l = m.SourceFileLoader("r", sys.argv[1]); sp = u.spec_from_loader("r", l)
r = u.module_from_spec(sp); l.exec_module(r)
print(r.end_cause("9", 1, 3661, 124))
PY
)
check "end_cause: rc 124 and silent line" 'echo "$out" | grep -q "rc 124, 61 min, out 0 bytes, last message: empty; silent-watch: no claude activity"'
rm "$ROUTE_OUT/9.err"
out=$(python3 -I - "$ROOT/tools/route-cards-to-workers" <<'PY'
import sys, importlib.machinery as m, importlib.util as u
l = m.SourceFileLoader("r", sys.argv[1]); sp = u.spec_from_loader("r", l)
r = u.module_from_spec(sp); l.exec_module(r)
print(r.end_cause("9", 1, 3661, 124))
PY
)
check "end_cause: no .err, no silent text" '! echo "$out" | grep -q silent'
grep -q 'silent-watch' "$ROOT/tools/route-start"; check "route-start starts the watcher" '[ $? -eq 0 ]'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
