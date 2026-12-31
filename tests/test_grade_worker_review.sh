#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4466: grade-worker-review ramps 1 -> 2 -> 4, one miss resets to 1, a week without a check is due.
R="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
G="python3 -I $R/tools/grade-worker-review"
[ -n "$TOOL" ] && G="python3 -I $TOOL"
F="$T/trust"
rate() { $G --file "$F" rate; }
[ "$(rate)" = 1 ] || { echo FAIL baseline; exit 1; }
for i in 1 2; do $G --file "$F" record agree --now $((1000+i)); done
[ "$(rate)" = 1 ] || { echo "FAIL 2 agrees"; exit 1; }
$G --file "$F" record agree --now 1003
[ "$(rate)" = 2 ] || { echo "FAIL 3 agrees"; exit 1; }
for i in 4 5 6; do $G --file "$F" record agree --now $((1000+i)); done
[ "$(rate)" = 4 ] || { echo "FAIL 6 agrees"; exit 1; }
$G --file "$F" due --runs-since 1 --now 1007 && { echo FAIL due-early; exit 1; }
$G --file "$F" due --runs-since 4 --now 1007 || { echo FAIL due-4; exit 1; }
$G --file "$F" due --runs-since 1 --now $((1006+604800)) || { echo FAIL due-week; exit 1; }
$G --file "$F" record missed:#9 --now 1008
[ "$(rate)" = 1 ] || { echo "FAIL miss did not reset"; exit 1; }
$G --file "$F" record wrong:#9 --now 1009 && [ "$(rate)" = 1 ] || { echo FAIL wrong; exit 1; }
$G --file "$F" record bogus 2>/dev/null && { echo FAIL bad grade accepted; exit 1; }
$G --file "$F" record missed: 2>/dev/null && { echo FAIL empty link accepted; exit 1; }
# #4474: grader pain signals: fire on a bad fixture, quiet on a clean one.
S="$T/sig"; sig() { $G --file "$S" signals | tr '\n' ' '; }
for i in 1 2 3 4 5; do $G --file "$S" record agree --now $i; done
[ -z "$(sig)" ] || { echo "FAIL clean not quiet: $(sig)"; exit 1; }
$G --file "$S" record missed:#1 --now 6
[ "$(sig)" = "miss-found " ] || { echo "FAIL miss: $(sig)"; exit 1; }
$G --file "$S" record wrong:#2 --now 7
[ "$(sig)" = "trend-falling " ] || { echo "FAIL trend: $(sig)"; exit 1; }
echo PASS
