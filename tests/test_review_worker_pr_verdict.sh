#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings; rc read in them
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4369: the auto reviewer gives a verdict on a guarded PR (a
# wiki/queue steps file): approve, send back, hash mismatch, symlink.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RV=$D/tools/review-worker-pr
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/g" "$T/nogit"
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
export BOARD_CONFIG=$T/board.env REVIEW_DIR=$T/out ROUTE_OWNER=owner
export REFUSALS_LOG=$T/ref.jsonl ROUTE_OUT=$T/routes
export CLAUDE_BIN=$T/bin/claude GRADE_CMD=$T/bin/grade EVIDENCE_CMD=/bin/true
export APPROVE_CMD=$T/bin/approve
export REVIEW_GIT_DIR=$T/g
unset REPO AUTO_APPROVE PROTECTED_REVIEW
G() { git -C "$T/g" -c user.name=t -c user.email=t@example.com "$@"; }
G init -q
mkdir -p "$T/g/wiki/queue" "$T/g/modules"
echo 'echo hi' >"$T/g/modules/a.sh"
SHA=$(sha256sum "$T/g/modules/a.sh" | cut -d' ' -f1)
steps() { printf 'gsu-file modules/a.sh /opt/x/a.sh %s\n' "$1" >"$T/g/wiki/queue/9.steps"; }
head_of() { G add -A; G commit -qm "$1"; G rev-parse HEAD; }
cat >"$T/bin/gh" <<EOT
#!/bin/bash
case "\$1 \$2" in
  "pr view") echo "\$*" | grep -q -- " -R o/p " || { echo "fatal: not a git repository" >&2; exit 1; }
    if echo "\$*" | grep -q statusCheckRollup; then cat "$T/ci.json"; else cat "$T/pr.json"; fi ;;
  "pr diff") printf 'diff --git a/x b/x\n+line\n' ;;
  "issue view") echo '{"title":"Card","body":"Body","comments":[]}' ;;
  "api user") echo owner ;;
  *) exit 1 ;;
esac
EOT
printf '#!/bin/bash\necho "grade 7/7"\n' >"$T/bin/grade"
printf '#!/bin/bash\necho "$@" >%s/approve.args\n' "$T" >"$T/bin/approve"
printf '#!/bin/bash\ncat >/dev/null\necho x >>%s/claude.calls\ncat %s/claude.out\n' "$T" "$T" >"$T/bin/claude"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH
echo '{"is_error":false,"structured_output":{"verdict":"no-blocking-findings","fixes":[]}}' >"$T/claude.out"
run() {
  printf '{"number":12,"title":"#133 x","body":"design","headRefName":"claude2/133-x","headRefOid":"%s","state":"OPEN","files":[{"path":"wiki/queue/9.steps"},{"path":"modules/a.sh"}],"comments":[]}\n' "$1" >"$T/pr.json"
  roll=${CI_ROLL:-}; [ -n "$roll" ] || roll='[{"name":"ci","conclusion":"'${CI_RES:-SUCCESS}'"}]'
  printf '{"headRefOid":"%s","statusCheckRollup":%s}\n' "$1" "$roll" >"$T/ci.json"
  rm -rf "$T/approve.args" "$T/claude.calls"
  (cd "$T/nogit" && "$RV" 12 >"$T/o" 2>"$T/e"); rc=$?
}
run_noci() { rm -f "$T/ci.json"; (cd "$T/nogit" && "$RV" 12 >"$T/o" 2>"$T/e"); rc=$?; }
fx() { grep -h "" "$REVIEW_DIR"/pr-12-*.md 2>/dev/null; }

steps "$SHA"; H=$(head_of good)
run "$H"
t "approve: ok verdict via approve-pr" '[ $rc = 0 ] && grep -qx "verdict: no-blocking-findings" "$T/o" && grep -q "^12 --head ${H:0:12}" "$T/approve.args"'
t "guarded run from outside a repo: verdict file at head" 'ls "$REVIEW_DIR"/pr-12-${H:0:12}-*.md >/dev/null'
t "approve: CI result kept" '[ -e "$REVIEW_DIR/pr-12-${H:0:12}.tests.log" ]'

touch "$REVIEW_DIR/pr-12-${H:0:12}.ok"
steps "$(printf 0%.0s $(seq 64))"; H=$(head_of bad)
run "$H"
t "hash mismatch: changes, no model call, no approve" '[ $rc = 0 ] && grep -qx "verdict: changes" "$T/o" && [ ! -e "$T/claude.calls" ] && [ ! -e "$T/approve.args" ] && fx | grep -q "not the pinned hash"'
t "send-back removes earlier .ok" '! ls "$REVIEW_DIR"/pr-12-*.ok >/dev/null 2>&1'

rm "$T/g/modules/a.sh"; ln -s /etc/passwd "$T/g/modules/a.sh"
steps "$SHA"; H=$(head_of link)
run "$H"
t "symlink root script: changes, not followed" 'grep -qx "verdict: changes" "$T/o" && fx | grep -q "is a symlink" && [ ! -e "$T/approve.args" ]'

rm "$T/g/modules/a.sh"; echo 'echo hi' >"$T/g/modules/a.sh"
echo 'ip=10.1.2.3' >>"$T/g/modules/a.sh"
steps "$(sha256sum "$T/g/modules/a.sh" | cut -d' ' -f1)"; H=$(head_of ip)
run "$H"
t "IP in a root script: changes" 'grep -qx "verdict: changes" "$T/o" && fx | grep -q "contains an IP"'

rm "$T/g/modules/a.sh"; echo 'echo hi' >"$T/g/modules/a.sh"
steps "$SHA"; H=$(head_of redci)
CI_RES=FAILURE run "$H"
t "failing CI at head: changes" 'grep -qx "verdict: changes" "$T/o" && fx | grep -q "CI fails at the PR head"'

# #3942/#4754: CI reads the newest run of each check name (ci_state.runs)
OLDF='{"name":"ci","conclusion":"FAILURE","startedAt":"2026-01-01T00:00:01Z"}'
NEWS='{"name":"ci","conclusion":"SUCCESS","startedAt":"2026-01-01T00:00:09Z"}'
NEWF='{"name":"ci","conclusion":"FAILURE","startedAt":"2026-01-01T00:00:09Z"}'
OLDS='{"name":"ci","conclusion":"SUCCESS","startedAt":"2026-01-01T00:00:01Z"}'
CTX='{"context":"ci/x","state":"FAILURE"}'
QUE='{"name":"slow","status":"QUEUED","conclusion":"","startedAt":""}'
rm -f "$REVIEW_DIR"/pr-12-*.md; CI_ROLL="[$OLDF,$NEWS]" run "$H"
t "CI: older failed run of a name that later passed is not red" '! fx | grep -q "CI fails at the PR head" && grep -qx "verdict: no-blocking-findings" "$T/o"'
rm -f "$REVIEW_DIR"/pr-12-*.md; CI_ROLL="[$OLDS,$NEWF]" run "$H"
t "CI: newest run failed (older passed) is still red" 'fx | grep -q "CI fails at the PR head: ci"'
rm -f "$REVIEW_DIR"/pr-12-*.md; CI_ROLL="[$NEWS,$CTX]" run "$H"
t "CI: a failed status context still counts" 'fx | grep -q "CI fails at the PR head: ci/x"'
rm -f "$REVIEW_DIR"/pr-12-*.md; CI_ROLL="[$NEWS,$QUE]" run "$H"
t "CI: a queued check still waits" '[ "$rc" = 2 ] && grep -q "not finished at the PR head: slow" "$T/e"'
rm -f "$REVIEW_DIR"/pr-12-*.md; CI_ROLL="[]" run "$H"
t "CI: empty rollup is no result" '[ "$rc" = 2 ] && grep -q "no GitHub CI result" "$T/e"'

# PR code must never run in the reviewer's account (pwn request):
# a PR whose tools/run-local-tests writes a marker leaves none.
mkdir -p "$T/g/tools"
printf '#!/bin/bash\ntouch %s/MARKER\n' "$T" >"$T/g/tools/run-local-tests"
chmod +x "$T/g/tools/run-local-tests"
steps "$SHA"; H=$(head_of pwn)
run "$H"
t "PR run-local-tests never runs: no marker" '[ ! -e "$T/MARKER" ] && grep -qx "verdict: no-blocking-findings" "$T/o"'

# the reviewer never approves its own change (decision 0302)
for f in tools/review-worker-pr tools/approve-pr wiki/howto/review-worker-prs.md .github/workflows/x.yml CODEOWNERS; do
  printf '{"number":12,"title":"#133 x","body":"d","headRefName":"claude2/133-x","headRefOid":"%s","state":"OPEN","files":[{"path":"%s"}],"comments":[]}\n' "$H" "$f" >"$T/pr.json"
  rm -f "$T/approve.args" "$T/claude.calls"
  "$RV" 12 >"$T/o" 2>"$T/e"
  t "self-guard $f: needs-main-review, no approve" 'grep -qx "verdict: needs-main-review" "$T/o" && [ ! -e "$T/approve.args" ] && [ ! -e "$T/claude.calls" ]'
done

# #4598: an exit 2 keeps its reason in a .retry line at the head
echo r >"$T/g/r.txt"; steps "$SHA"; H=$(head_of retry)
run "$H"; run_noci
t "exit 2 writes pr-N-HEAD12.retry with the reason" '[ $rc = 2 ] && grep -q "gh failed" "$REVIEW_DIR/pr-12-${H:0:12}.retry"'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
