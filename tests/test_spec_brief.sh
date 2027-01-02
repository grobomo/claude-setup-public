#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #5008: the spec brief: size cap, required parts, delegate --brief, and the
# verbatim gate (a spec missing one evidence path fails).
# Run: bash tests/test_spec_brief.sh
cd "$(dirname "$0")/.." || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
export STATE_DIR=$D/s
fail=0
t() { local n=$1; shift
  if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
rows() { cat "$STATE_DIR/delegate.jsonl" 2>/dev/null | wc -l; }
echo log >"$D/ev1.log"; echo log >"$D/ev2.log"
cat >"$D/brief" <<B
Quote: "make the spec agent write the spec" (chat 2027-01-01 10:00:00 CST)
Decision: the manager hands a brief to a spec agent.
The agent writes the full spec.
Evidence:
- $D/ev1.log
- $D/ev2.log
Tried: a hand-written spec lost the evidence paths.
Done when:
- the brief gate passes
- the output is under 1.5 KB
B
SPEC="Plan: spec agent. Facts: the user said \"make the spec agent write the spec\". Evidence $D/ev1.log and $D/ev2.log. Step 1: build it. Files: tools/delegate. Done when: the brief gate passes; the output is under 1.5 KB."
echo "$SPEC" >"$D/spec"
tools/delegate --brief "$D/brief" >"$D/o"; rc=$?
t "brief accepted ($rc)" [ "$rc" = 0 ]
t "key printed" grep -q '^dl-[0-9a-f]\{8\}$' "$D/o"
t "row is a draft brief row" bash -c 'grep -q "\"brief\": true" "$1/delegate.jsonl" && grep -q "\"draft\": true" "$1/delegate.jsonl"' _ "$STATE_DIR"
t "1 row" [ "$(rows)" = 1 ]
# size cap
{ cat "$D/brief"; printf 'Tried: %01600d\n' 0; } >"$D/big"
tools/delegate --brief "$D/big" 2>"$D/e"; rc=$?
t "oversize brief refused rc 2 ($rc)" [ "$rc" = 2 ]
t "names the cap" grep -q 'over the 1536 byte cap' "$D/e"
t "no row for oversize" [ "$(rows)" = 1 ]
# missing part
grep -v '^Tried' "$D/brief" >"$D/notried"
tools/delegate --brief "$D/notried" 2>"$D/e"; rc=$?
t "brief without Tried refused ($rc)" [ "$rc" = 2 ]
t "names Tried" grep -q 'no Tried' "$D/e"
sed "s#ev2.log#nope.log#" "$D/brief" >"$D/nofile"
tools/delegate --brief "$D/nofile" 2>"$D/e"; rc=$?
t "missing evidence file refused ($rc)" [ "$rc" = 2 ]
tools/delegate --brief "$D/brief" "extra text" 2>/dev/null; rc=$?
t "--brief with TEXT refused ($rc)" [ "$rc" = 2 ]
# gate
tools/spec-brief-gate "$D/brief" "$D/spec" >"$D/g"; rc=$?
t "complete spec passes ($rc)" [ "$rc" = 0 ]
echo "${SPEC/ and $D\/ev2.log/}" >"$D/s2"
tools/spec-brief-gate "$D/brief" "$D/s2" >"$D/g"; rc=$?
t "spec missing an evidence path fails ($rc)" [ "$rc" = 1 ]
t "miss names the path" grep -q "evidence: $D/ev2.log" "$D/g"
echo "${SPEC/the brief gate passes/it works}" >"$D/s3"
tools/spec-brief-gate "$D/brief" "$D/s3" >"$D/g"
t "spec missing a done-when item fails" grep -q 'done-when: the brief gate passes' "$D/g"
echo "${SPEC/make the spec agent write/make an agent write}" >"$D/s4"
tools/spec-brief-gate "$D/brief" "$D/s4" >"$D/g"
t "spec with a changed quote fails" grep -q '^quote:' "$D/g"
echo "Plan: x. Evidence $D/ev1.log $D/ev2.log \"make the spec agent write the spec\" the brief gate passes the output is under 1.5 KB" >"$D/s5"
tools/spec-brief-gate "$D/brief" "$D/s5" >"$D/g"
t "a non-full spec fails the full-spec gate" grep -q 'spec lacks' "$D/g"
echo "$SPEC Fix: a bug." >"$D/s6"
tools/spec-brief-gate "$D/brief" "$D/s6" >"$D/g"
t "fix text without RCA fails the RCA gate" grep -q 'RCA gate' "$D/g"
exit $fail
