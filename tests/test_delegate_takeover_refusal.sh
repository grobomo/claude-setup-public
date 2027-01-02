#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# tools/delegate (#4654): a fix-cap takeover job that leaves out an
# open fix of the PR's review is refused; the tool's text passes.
set -u
cd "$(dirname "$0")/.." || exit 1
. tests/lib/takeover-fixture.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export REVIEW_DIR=$T/rev STATE_DIR=$T/state
mk_reviews
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
rows() { wc -l < "$STATE_DIR/delegate.jsonl" 2>/dev/null || echo 0; }
err=$(tools/delegate --draft "PR 4045 is past its fix cap: fix the body stat. RCA: none because review findings only" 2>&1 >/dev/null); rc=$?
[ $rc = 2 ] && ok "hand job refused" || no "hand job rc=$rc"
case $err in *"leaves out 4"*) ok "says 4 missing";; *) no "msg: $err";; esac
[ "$(rows)" = 0 ] && ok "no row" || no "row written"
tools/delegate --draft "a p0-support:fix-cap-takeover job with no number" 2>/dev/null; rc=$?
[ $rc = 2 ] && ok "no PR N refused" || no "no PR rc=$rc"
job=$(tools/takeover-job-text 4045)
tools/delegate --draft "$job" >/dev/null; rc=$?
[ $rc = 0 ] && ok "tool job accepted" || no "tool job rc=$rc"
grep -q 'Takeover: PR 4045\.' "$STATE_DIR/delegate.jsonl" && ok "tool job carries Takeover line (#4665)" || no "no Takeover line"
tools/delegate --draft "PR 77 is past its fix cap: merge it. RCA: none because no findings open" >/dev/null; rc=$?
[ $rc = 0 ] && ok "no open fix: no check" || no "pr77 rc=$rc"
tools/delegate --draft "write a doc page about logs" >/dev/null; rc=$?
[ $rc = 0 ] && ok "other job untouched" || no "other rc=$rc"
exit $fail
