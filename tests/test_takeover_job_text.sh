#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# tools/takeover-job-text (#4654): a review with 3 fixes and one
# still-open line gives a job quoting all 4; no-blocking gives no job.
set -u
cd "$(dirname "$0")/.." || exit 1
. tests/lib/takeover-fixture.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export REVIEW_DIR=$T/rev
mk_reviews
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
out=$(tools/takeover-job-text 4045); rc=$?
[ $rc = 0 ] && ok "exit 0" || no "exit $rc"
for s in "Explain the red CI at d578ecf in the body." \
  "Run the grade-worker-pr file --fix-stat on the body." \
  "Add the test_schema.sh file to the Tests section." \
  "E1 open: not shown resolved" "head 3c3f448" \
  "p0-support:fix-cap-takeover"; do
  case $out in *"$s"*) ok "has: $s";; *) no "missing: $s";; esac
done
case $out in *tools/grade*) no "raw path left";; *) ok "paths described";; esac
n=$(tools/takeover-job-text 4045 --items | wc -l)
[ "$n" = 4 ] && ok "4 items" || no "items: $n"
out=$(tools/takeover-job-text 77 2>/dev/null); rc=$?
[ $rc = 3 ] && [ -z "$out" ] && ok "no-blocking: no job" || no "no-blocking rc=$rc"
tools/takeover-job-text 9 2>/dev/null; rc=$?
[ $rc = 4 ] && ok "no file: exit 4" || no "no file rc=$rc"
tools/takeover-job-text 4045 --head 3c3f448 >/dev/null && ok "--head" || no "--head"
tools/takeover-job-text 4045 --head ffff 2>/dev/null; rc=$?
[ $rc = 4 ] && ok "--head other: 4" || no "--head other rc=$rc"
exit $fail
