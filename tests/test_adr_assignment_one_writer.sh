#!/bin/bash
# #1422: ADR 0124 and its plan exist, link each other, are indexed, and
# the RCA 0014 update points to them. Usage: bash tests/test_adr_assignment_one_writer.sh
# R=path: tree to check (default: this repo; a mutated copy in tests).
D=$(cd "$(dirname "$0")/.." && pwd)
R=${R:-$D}
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
A=$R/wiki/decisions/0124-assignment-has-one-writer.md
P=$R/wiki/plans/assignment-one-source.md
[ -f "$A" ] && ok "ADR file exists" || no "ADR file exists"
[ -f "$P" ] && ok "plan file exists" || no "plan file exists"
grep -q '^Topics: ' "$A" 2>/dev/null && ok "ADR has Topics" || no "ADR has Topics"
grep -q 'Supersedes.*0094-now-grace-period.md' "$A" 2>/dev/null && ok "ADR supersedes 0094" || no "ADR supersedes 0094"
grep -q 'rca/0014-now-column-four-writers.md' "$A" 2>/dev/null && ok "ADR updates RCA 0014" || no "ADR updates RCA 0014"
grep -q 'decisions/0124-assignment-has-one-writer.md' "$P" 2>/dev/null && ok "plan links ADR" || no "plan links ADR"
grep -q '^## Phases' "$P" 2>/dev/null && ok "plan has Phases" || no "plan has Phases"
grep -q 'assignment-one-source.md' "$A" 2>/dev/null && ok "ADR links plan" || no "ADR links plan"
grep -q 'decisions/0124-assignment-has-one-writer.md' "$R/wiki/README.md" && ok "ADR indexed" || no "ADR indexed"
grep -q 'plans/assignment-one-source.md' "$R/wiki/README.md" && ok "plan indexed" || no "plan indexed"
grep -q '0124-assignment-has-one-writer.md' "$R/wiki/rca/0014-now-column-four-writers.md" && ok "RCA 0014 updated" || no "RCA 0014 updated"
for f in "$R/wiki/decisions/0094-now-grace-period.md"; do [ -f "$f" ] && ok "0094 still there" || no "0094 still there"; done
exit $fail
