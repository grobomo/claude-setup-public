#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2034 # rc is read inside check eval strings
# Test for tools/chore-kinds/deep-github-review (#4839): the kind runs against a
# fake gh and a fake agent; one ok line, a protected path gives "needs manager",
# and only issues named in the report are posted to.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; echo "     out: $out"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/st ROUTE_FLAGS=$T/st/flags.jsonl CHORE_NOW=1800000000
export GH=$T/gh REVIEW_NOW=2026-12-10T00:00:00Z STALE_DAYS=3 REPO=O/R BOARD_CARDS_CMD=true POSTS=$T/posts F=$T
mkdir -p "$T/st"
# one open issue whose newest comment is the user's: UNANSWERED
echo '[{"number":1,"title":"q","state":"open","created_at":"2026-12-09T00:00:00Z","updated_at":"2026-12-09T12:00:00Z","closed_at":null,"body":"q","user":{"type":"User"},"labels":[],"author_association":"OWNER"}]' > "$T/issues.json"
echo '[{"issue_url":"https://x/issues/1","created_at":"2026-12-09T01:00:00Z","body":"question","user":{"type":"User"},"author_association":"OWNER"}]' > "$T/comments.json"
cat > "$T/gh" <<'X'
#!/usr/bin/env bash
case "$*" in
  "api --paginate repos/O/R/issues?"*) cat "$F/issues.json" ;;
  "api --paginate repos/O/R/issues/comments?"*) cat "$F/comments.json" ;;
  "api repos/O/R/issues/"*"/comments "*) echo "$*" >> "$POSTS" ;;
  *) echo "fake gh: $*" >&2; exit 1 ;;
esac
X
chmod +x "$T/gh"
K="python3 -I tools/chore-kinds/deep-github-review"
CA="python3 -I tools/chore-agent"

# 1 good run: posts to #1 only, drops #99 (not in the report), one ok line
export CHORE_AGENT_CMD='cat >/dev/null; echo "COMMENT O/R#1: done, see #4839"; echo "COMMENT O/R#99: stray"; echo noise'
out=$($K 2>&1); rc=$?
check "1 one ok line" '[ $rc = 0 ] && [ "$out" = "ok 1 comment(s) posted, 1 dropped" ]'
check "1 posted once with the [claude] prefix" '[ "$(wc -l < "$POSTS")" = 1 ] && grep -q "body=\[claude\] done" "$POSTS" && grep -q "issues/1/comments" "$POSTS"'

# 2 protected path in a reply: not posted, needs manager
: > "$POSTS"
export CHORE_AGENT_CMD='cat >/dev/null; echo "COMMENT O/R#1: I edited tools/secretary for you"'
out=$($K 2>&1); rc=$?
check "2 protected path: needs manager" '[ $rc = 1 ] && [[ $out == "needs manager tools/secretary in a reply to O/R#1"* ]]'
check "2 nothing posted" '[ ! -s "$POSTS" ]'

# 3 no findings: nothing to review, the agent is not started
echo '[]' > "$T/issues.json"; echo '[]' > "$T/comments.json"
export CHORE_AGENT_CMD="touch $T/agent-ran"
out=$($K 2>&1); rc=$?
check "3 nothing to review" '[ $rc = 0 ] && [ "$out" = "ok nothing to review" ] && [ ! -e "$T/agent-ran" ]'

# 4 agent failure and gh failure are failed lines
echo '[{"number":1,"title":"q","state":"open","created_at":"2026-12-09T00:00:00Z","updated_at":"2026-12-09T12:00:00Z","closed_at":null,"body":"q","user":{"type":"User"},"labels":[],"author_association":"OWNER"}]' > "$T/issues.json"
echo '[{"issue_url":"https://x/issues/1","created_at":"2026-12-09T01:00:00Z","body":"question","user":{"type":"User"},"author_association":"OWNER"}]' > "$T/comments.json"
export CHORE_AGENT_CMD='echo broke >&2; exit 4'
out=$($K 2>/dev/null); rc=$?
check "4 agent failed" '[ $rc = 1 ] && [[ $out == "failed agent rc=4 broke" ]]'
out=$(GH=/bin/false $K 2>/dev/null); rc=$?
check "4b gh failed" '[ $rc = 1 ] && [[ $out == "failed github-review-report"* ]]'

# 5 through tools/chore-agent: the health result is the kind's ok line
export CHORE_AGENT_CMD='cat >/dev/null; echo "COMMENT O/R#1: hi"'
out=$($CA deep-github-review); rc=$?
check "5 chore-agent result is the ok line" '[ $rc = 0 ] && [[ $out == "chore-agent deep-github-review: ok 1 comment(s) posted" ]]'
unset CHORE_AGENT_CMD
check "5b --list has the kind" '$CA --list | grep -qx deep-github-review'
check "6 agent gets only read tools" 'grep -q "\"--tools\", \"Read,Grep,Glob\"" tools/chore-kinds/deep-github-review'
[ $fail = 0 ] && echo "all ok" || echo "$fail FAILED"
exit $fail
