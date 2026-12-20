#!/bin/bash
# Tests for tools/error-tick-report (#1706): ranking, empty input,
# lock-held dropped, window, bad lines.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
R=${REPORT:-$D/tools/error-tick-report}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
N=100000
row() { echo "{\"t\":$1,\"w\":\"$2\",\"state\":\"$3\",\"why\":\"$4\"}"; }
{
  row $((N-3000)) w1 error "git push failed"
  row $((N-2400)) w1 busy ok
  row $((N-2000)) w2 error "no token"
  row $((N-1700)) w2 error "no token"
  row $((N-1580)) w2 busy ok
  row $((N-1000)) w1 error lock-held
  row $((N-900)) w1 busy ok
  echo "not json"
} >"$T/f"
O=$(python3 -I "$R" --file "$T/f" --now $N --hours 1)
t "both causes printed" 'echo "$O" | grep -q "git push failed" && echo "$O" | grep -q "no token"'
t "ranked by minutes (git push 10m first)" '[ "$(echo "$O" | grep -n "git push" | cut -d: -f1)" -lt "$(echo "$O" | grep -n "no token" | cut -d: -f1)" ]'
t "minutes right (10 and 7)" 'echo "$O" | grep -q "^10 " && echo "$O" | grep -q "^7 "'
t "lock-held not a cause" '! echo "$O" | grep -q lock-held'
t "per worker lines" 'echo "$O" | grep -q "w2 7m"'
t "empty file" '[ "$(: >"$T/e"; python3 -I "$R" --file "$T/e" --now $N)" = "no error ticks" ]'
t "missing file" '[ "$(python3 -I "$R" --file "$T/none" --now $N)" = "no error ticks" ]'
t "window excludes old rows" '[ "$(python3 -I "$R" --file "$T/f" --now $((N+99999)) --hours 1)" = "no error ticks" ]'
t "--top 1" '[ "$(python3 -I "$R" --file "$T/f" --now $N --top 1 | grep -c "no token")" = 0 ]'
exit $fail
