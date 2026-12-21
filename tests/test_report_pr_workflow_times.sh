#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/report-pr-workflow-times (#1454): fake gh, seeded runs.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
# workflow A: 4, 10, 30 min (median 10, max 30); B: 2 and 4 (median 3)
python3 - "$T/runs.json" <<'PY'
import json, sys
def r(w, m):
    return {"workflowName": w, "status": "completed", "startedAt": "2026-12-18T10:00:00Z",
            "updatedAt": "2026-12-18T10:%02d:00Z" % m if m < 60 else ""}
ip = {"workflowName": "A", "status": "in_progress",
      "startedAt": "2026-12-18T10:00:00Z", "updatedAt": "2026-12-18T10:01:00Z"}
json.dump([ip, r("A", 4), r("A", 30), r("A", 10), r("B", 2), r("B", 4)],
          open(sys.argv[1], "w"))
PY
printf '#!/bin/sh\necho "$*" >"%s/args"\ncat "%s/runs.json"\n' "$T" "$T" >"$T/gh"
chmod +x "$T/gh"
out=$(GH=$T/gh "$D/tools/report-pr-workflow-times"); rc=$?
t "exit 0" '[ $rc = 0 ]'
t "asks for 50 pull_request runs" 'grep -q -- "--event pull_request --limit 50" "$T/args"'
t "A: count 3, median 10.0, max 30.0" 'grep -q "^    3    10.0    30.0$" <<<"$out"'
t "B: count 2, median 3.0, max 4.0" 'grep -q "^    2     3.0     4.0$" <<<"$out"'
t "in-progress run skipped, count shown" 'grep -q "^skipped 1 in progress$" <<<"$out"'
t "asks for status field" 'grep -q "status" "$T/args"'
t "at most 38 columns" '! awk "length>38" <<<"$out" | grep -q .'
printf '#!/bin/sh\nexit 1\n' >"$T/gh"
t "gh failure: plain line, exit 0" 'GH=$T/gh "$D/tools/report-pr-workflow-times" | grep -q "cannot read runs"'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
