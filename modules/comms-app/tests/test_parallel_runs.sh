#!/bin/bash
# #298: two copies of the comms-app suite at once must both pass.
# Ports are shared by all users; fixed ports made parallel runs hit
# each other's servers. Set TEST_PORT=N here to see the old failure
# (both runs then use the same port).
D=$(dirname "$0")
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
bash "$D/test_serve_comms_app.sh" > "$T/a" 2>&1 & A=$!
bash "$D/test_serve_comms_app.sh" > "$T/b" 2>&1 & B=$!
wait $A; ra=$?
wait $B; rb=$?
fail=0
for r in a b; do
  s=$(tail -n 1 "$T/$r")
  case $s in
    "passed "*", failed 0") echo "PASS  run $r: $s";;
    *) echo "FAIL  run $r: $s"; fail=1
       grep -A1 '^FAIL' "$T/$r" | sed "s/^/      $r: /";; # #1173
  esac
done
if [ $ra -ne 0 ] || [ $rb -ne 0 ]; then echo "FAIL  exit codes $ra $rb"; fail=1; fi
exit $fail
