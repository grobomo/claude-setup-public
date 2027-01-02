#!/usr/bin/env bash
# shellcheck disable=SC2034,SC2016,SC1091
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for tools/report-token-usage (#4736): fixture day, loop + runaway.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
R=${REPORT:-$D/tools/report-token-usage}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
mkdir -p "$T/mgr" "$T/worker-big" "$T/worker-small"
A='{"timestamp":"2026-12-30T10:0M:00Z","message":{"role":"assistant","usage":{"input_tokens":I,"output_tokens":O,"cache_read_input_tokens":5},"content":[{"type":"tool_use","name":"Bash"}]}}'
C='{"timestamp":"2026-12-30T10:00:00Z","isCompactSummary":true,"message":{"role":"user"}}'
for i in 1 2 3 4; do echo "$C"; done > "$T/mgr/s1.jsonl"
echo "$A" | sed 's/0M/01/;s/I/100/;s/O/10/' >> "$T/mgr/s1.jsonl"
for m in 1 2 3; do echo "$A" | sed "s/0M/2$m/;s/I/50000/;s/O/9000/"; done > "$T/worker-big/s1.jsonl"
echo "$A" | sed 's/0M/05/;s/I/300/;s/O/30/' > "$T/worker-small/s1.jsonl"
echo "$A" | sed 's/0M/05/;s/I/999/;s/O/9/' | sed 's/2026-12-30/2026-12-29/' > "$T/worker-small/old.jsonl"
out=$(python3 -I "$R" --dir "$T" --day 2026-12-30)
t "names compaction loop" 'echo "$out" | grep -q "COMPACTION LOOP: mgr: 4"'
t "names runaway worker" 'echo "$out" | grep -q "RUNAWAY: worker-big"'
t "runaway shows top tool" 'echo "$out" | grep -q "Bash=3"'
t "day filter drops other day" '! echo "$out" | grep -q "in=999"'
t "facts line" 'python3 -I "$R" --dir "$T" --day 2026-12-30 --facts | grep -q "^TOKENS day=2026-12-30 .* flags=2"'
t "empty dir no flags" 'python3 -I "$R" --dir "$T/none" | grep -q "no flags"'
# #4751: the report stays in the reporter list as a code report
# with no "at": listed (runner + live map) but no hub task.
J="$(dirname "$R")/../modules/phase5/report-tasks.json"
t "listed in report-tasks, no at" 'python3 -I -c "import json,sys; r=[x for x in json.load(open(sys.argv[1]))[\"reports\"] if x.get(\"ref\")==\"tools/report-token-usage\"]; sys.exit(not (len(r)==1 and r[0][\"kind\"]==\"code\" and \"at\" not in r[0]))" "$J"'
exit $fail
