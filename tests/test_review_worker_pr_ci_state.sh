#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings; rc read in them
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4789: the auto reviewer gives the model the check states read at the
# head (no stale CI fail, no paste ask while CI run-local-tests is green);
# code edits no finding. Pending CI is main's #4798 contract (exit 2).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RV=${RV:-$D/tools/review-worker-pr}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/g" "$T/nogit"
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
export BOARD_CONFIG=$T/board.env REVIEW_DIR=$T/out ROUTE_OWNER=owner
export REFUSALS_LOG=$T/ref.jsonl ROUTE_OUT=$T/routes
export CLAUDE_BIN=$T/bin/claude GRADE_CMD=$T/bin/grade EVIDENCE_CMD=/bin/true
export APPROVE_CMD=$T/bin/approve REVIEW_GIT_DIR=$T/g
unset REPO AUTO_APPROVE PROTECTED_REVIEW
G() { git -C "$T/g" -c user.name=t -c user.email=t@example.com "$@"; }
G init -q
mkdir -p "$T/g/wiki/queue" "$T/g/modules"
echo 'echo hi' >"$T/g/modules/a.sh"
SHA=$(sha256sum "$T/g/modules/a.sh" | cut -d' ' -f1)
printf 'gsu-file modules/a.sh /opt/x/a.sh %s\n' "$SHA" >"$T/g/wiki/queue/9.steps"
G add -A; G commit -qm one; H=$(G rev-parse HEAD)
cat >"$T/bin/gh" <<EOT
#!/bin/bash
case "\$1 \$2" in
  "pr view") if echo "\$*" | grep -q statusCheckRollup; then cat "$T/ci.json"; else cat "$T/pr.json"; fi ;;
  "pr diff") printf 'diff --git a/x b/x\n+line\n' ;;
  "issue view") echo '{"title":"Card","body":"Body","comments":[]}' ;;
  "api user") echo owner ;;
  *) exit 1 ;;
esac
EOT
printf '#!/bin/bash\necho "grade 7/7"\n' >"$T/bin/grade"
printf '#!/bin/bash\nexit 0\n' >"$T/bin/approve"
printf '#!/bin/bash\ncat >"%s/claude.stdin"\necho x >>%s/claude.calls\ncat %s/claude.out\n' "$T" "$T" "$T" >"$T/bin/claude"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH
# model FIX: the model answer; FIX empty = no findings
model() {
  python3 - "$1" >"$T/claude.out" <<'PY'
import json, sys
f = [sys.argv[1]] if sys.argv[1] else []
print(json.dumps({"is_error": False, "structured_output": {"verdict": "changes" if f else "no-blocking-findings", "fixes": f}}))
PY
}
# run FILE CHECKS_JSON [COMMENT]: FILE wiki/queue/9.steps = guarded, x.txt = plain
run() {
  local c='[]'
  [ -n "${3:-}" ] && c=$(python3 -c 'import json,sys; print(json.dumps([{"author":{"login":"owner"},"body":sys.argv[1]+"\n<!-- manager: changes -->"}]))' "$3")
  printf '{"number":12,"title":"#133 x","body":"design","headRefName":"claude2/133-x","headRefOid":"%s","state":"OPEN","files":[{"path":"%s"}],"comments":%s}\n' "$H" "$1" "$c" >"$T/pr.json"
  printf '{"headRefOid":"%s","statusCheckRollup":%s}\n' "$H" "$2" >"$T/ci.json"
  rm -rf "$T/claude.calls" "$T/claude.stdin" "$T/out"
  (cd "$T/nogit" && "$RV" 12 >"$T/o" 2>"$T/e"); rc=$?
}
fx() { grep -h "" "$REVIEW_DIR"/pr-12-*.md 2>/dev/null; }
ck() { printf '{"name":"%s","conclusion":"%s","status":"COMPLETED"}' "$1" "$2"; }
echo '{"is_error":false,"structured_output":{"verdict":"no-blocking-findings","fixes":[]}}' >"$T/claude.out"
S=wiki/queue/9.steps

# (a) the model sees the check states read at the head (b, c of RCA 0191)
run $S "[$(ck wiki SUCCESS),$(ck run-local-tests SUCCESS)]" "Fix wiki=fail at commit 05ed3b7."
t "a CI block with the head states reaches the model" '[ $rc = 0 ] && grep -q "CI checks at the PR head" "$T/claude.stdin" && grep -q "^wiki=success" "$T/claude.stdin" && grep -q "^run-local-tests=success" "$T/claude.stdin"'
t "a send-back reaches the model as written (code edits nothing)" 'grep -q "Fix wiki=fail at commit 05ed3b7" "$T/claude.stdin"'
t "a system prompt names the block, the stale fail and the paste ask" 'grep -q "CI checks at the PR head" "$RV" && grep -q "paste the tools/run-local-tests" "$RV"'
# (b) red at the head: still a CI finding, no model call (unchanged)
run $S "[$(ck lint FAILURE),$(ck run-local-tests SUCCESS)]"
t "b red check: changes, CI fails, no model call" '[ $rc = 0 ] && grep -qx "verdict: changes" "$T/o" && fx | grep -q "CI fails at the PR head: lint" && [ ! -e "$T/claude.calls" ]'
run $S "[$(ck lint FAILURE),$(ck lint SUCCESS)]"
t "b a later green entry does not hide a red one" '[ $rc = 0 ] && fx | grep -q "CI fails at the PR head: lint"'
# (c) a model finding stays whatever the CI state: code never erases it
model "Paste the tools/run-local-tests result: the local run is not shown."
run $S "[$(ck run-local-tests SUCCESS)]"
t "c model finding stays even when that check is green" 'grep -qx "verdict: changes" "$T/o" && fx | grep -qi "paste"'
# (d) pending: main's contract (#4798): exit 2, a .retry, no verdict
run $S "[$(ck run-local-tests '')]"
t "d pending: exit 2 with a .retry (main's CI wait), no model call" '[ $rc = 2 ] && grep -q "CI wait: not finished" "$REVIEW_DIR/pr-12-${H:0:12}.retry" && [ ! -e "$T/claude.calls" ]'
echo '{"is_error":false,"structured_output":{"verdict":"no-blocking-findings","fixes":[]}}' >"$T/claude.out"
# (g) a PR that is not guarded makes no CI call
echo '{"is_error":false,"structured_output":{"verdict":"no-blocking-findings","fixes":[]}}' >"$T/claude.out"
run x.txt "[$(ck lint FAILURE)]"
t "g unguarded: no CI read" '[ $rc = 0 ] && ! [ -e "$REVIEW_DIR/pr-12-${H:0:12}.tests.log" ]'
echo "passed $pass failed $fail"
[ "$fail" = 0 ]
