#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings; rc read in them
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4798: CI not done yet is a retry (exit 2), not a changes verdict.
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
printf '#!/bin/bash\necho "$@" >%s/approve.args\n' "$T" >"$T/bin/approve"; chmod +x "$T/bin/approve"
printf '#!/bin/bash\ntee %s/claude.in >/dev/null\necho x >>%s/claude.calls\ncat %s/claude.out\n' "$T" "$T" "$T" >"$T/bin/claude"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH
echo '{"is_error":false,"structured_output":{"verdict":"no-blocking-findings","fixes":[]}}' >"$T/claude.out"
run() {
  printf '{"number":12,"title":"#133 x","body":"design","headRefName":"claude2/133-x","headRefOid":"%s","state":"OPEN","files":[{"path":"wiki/queue/9.steps"},{"path":"modules/a.sh"}],"comments":[]}\n' "$1" >"$T/pr.json"
  printf '{"headRefOid":"%s","statusCheckRollup":[{"name":"ci","conclusion":"%s"}]}\n' "$1" "${CI_RES:-SUCCESS}" >"$T/ci.json"
  rm -rf "$T/approve.args" "$T/claude.calls"
  (cd "$T/nogit" && "$RV" 12 >"$T/o" 2>"$T/e"); rc=$?
}
run_noci() { rm -f "$T/ci.json"; (cd "$T/nogit" && "$RV" 12 >"$T/o" 2>"$T/e"); rc=$?; }
fx() { grep -h "" "$REVIEW_DIR"/pr-12-*.md 2>/dev/null; }
printf '#!/bin/bash\nexit 0\n' >"$T/bin/approve"; chmod +x "$T/bin/approve"
i=0
next() { i=$((i+1)); echo "# $i" >>"$T/g/modules/a.sh"; SHA=$(sha256sum "$T/g/modules/a.sh" | cut -d" " -f1); steps "$SHA"; H=$(head_of "w$i"); }
for R in PENDING IN_PROGRESS; do
  next; CI_RES=$R run "$H"
  t "$R: exit 2, no review file" '[ $rc = 2 ] && ! ls "$REVIEW_DIR"/pr-12-"${H:0:12}"-*.md >/dev/null 2>&1'
  t "$R: .retry names the wait" 'grep -q "CI wait: not finished" "$REVIEW_DIR/pr-12-${H:0:12}.retry"'
done
next; run "$H"; echo '{"headRefOid":"'"$H"'","statusCheckRollup":[]}' >"$T/ci.json"
(cd "$T/nogit" && "$RV" 12 >"$T/o" 2>"$T/e"); rc=$?
t "no CI yet: exit 2, no changes" '[ $rc = 2 ] && ! grep -qx "verdict: changes" "$T/o"'
next; run "$H"; echo '{"headRefOid":"0000000000000000000000000000000000000000","statusCheckRollup":[]}' >"$T/ci.json"
rm -f "$REVIEW_DIR"/pr-12-*.md; (cd "$T/nogit" && "$RV" 12 >"$T/o" 2>"$T/e"); rc=$?
t "head moved: exit 2" '[ $rc = 2 ] && grep -q "CI wait: the PR head moved" "$T/e"'
next; CI_RES=FAILURE run "$H"
t "FAILURE: still a changes verdict" '[ $rc = 0 ] && grep -qx "verdict: changes" "$T/o" && fx | grep -q "CI fails at the PR head: ci"'
next; CI_RES=SUCCESS run "$H"
t "SUCCESS: approved" '[ $rc = 0 ] && grep -qx "verdict: no-blocking-findings" "$T/o"'
# #5216: the model sees the newest CI results at the head
next; CI_RES=SUCCESS run "$H"
t "CI results go to the model" 'grep -q "^- ci: success" "$T/claude.in" && grep -q "CI results at the PR head ${H:0:12}" "$T/claude.in"'
next; run "$H"; echo '{"headRefOid":"'"$H"'","statusCheckRollup":[{"name":"leaks/scan","conclusion":"FAILURE","startedAt":"2027-01-01T01:00:00Z"},{"name":"leaks/scan","conclusion":"SUCCESS","startedAt":"2027-01-01T02:00:00Z"}]}' >"$T/ci.json"
(cd "$T/nogit" && "$RV" 12 >"$T/o" 2>"$T/e"); rc=$?
t "older red run does not count; green shown" '[ $rc = 0 ] && grep -qx "verdict: no-blocking-findings" "$T/o" && grep -q "^- leaks/scan: success" "$T/claude.in" && ! grep -q "leaks/scan: failure" "$T/claude.in"'
# RCA 0196 sensor: a wait past CI_WAIT_PAIN_MIN at one head raises stuck_pr
printf '#!/bin/bash\necho "$@" >>%s/pain.args\n' "$T" >"$T/bin/pain"; chmod +x "$T/bin/pain"
export PAIN_CMD=$T/bin/pain
next; CI_RES=PENDING run "$H"
t "first wait: no pain" '[ $rc = 2 ] && [ ! -e "$T/pain.args" ]'
touch -d "2 hours ago" "$REVIEW_DIR/pr-12-${H:0:12}.ciwait"
CI_RES=PENDING run "$H"
t "wait > 60 min: stuck_pr rca.0196" '[ $rc = 2 ] && grep -q -- "--kind stuck_pr --source rca.0196" "$T/pain.args"'
echo "passed $pass failed $fail"
[ "$fail" = 0 ]
