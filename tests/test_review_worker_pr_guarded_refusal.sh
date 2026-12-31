#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings; rc read in them
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4620: a refused guarded approve is a send-back (rc 8, 5); rc 7 is a push race.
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
printf '#!/bin/bash\ncat >/dev/null\necho x >>%s/claude.calls\ncat %s/claude.out\n' "$T" "$T" >"$T/bin/claude"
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
for RC in 8 5; do
  printf '#!/bin/bash\necho "no rca here rc%s"\nexit %s\n' "$RC" "$RC" >"$T/bin/approve"; chmod +x "$T/bin/approve"
  echo "# $RC" >>"$T/g/modules/a.sh"; SHA=$(sha256sum "$T/g/modules/a.sh" | cut -d" " -f1); steps "$SHA"; H=$(head_of "g$RC")
  run "$H"
  t "rc $RC: exit 0, verdict changes, refusal text is the fix" '[ $rc = 0 ] && grep -qx "verdict: changes" "$T/o" && fx | grep -q "approve-pr refused (rc $RC): no rca here rc$RC"'
  t "rc $RC: no .ok left" '! ls "$REVIEW_DIR"/pr-12-*.ok >/dev/null 2>&1'
done
printf '#!/bin/bash\necho "head moved" >&2\nexit 7\n' >"$T/bin/approve"; chmod +x "$T/bin/approve"
echo "# 7" >>"$T/g/modules/a.sh"; SHA=$(sha256sum "$T/g/modules/a.sh" | cut -d" " -f1); steps "$SHA"; H=$(head_of g7)
run "$H"
t "rc 7 (head moved): no changes verdict" '! grep -qx "verdict: changes" "$T/o" && [ $rc = 3 ]'
printf '#!/bin/bash\necho boom >&2\nexit 2\n' >"$T/bin/approve"; chmod +x "$T/bin/approve"
echo "# 2" >>"$T/g/modules/a.sh"; SHA=$(sha256sum "$T/g/modules/a.sh" | cut -d" " -f1); steps "$SHA"; H=$(head_of g2)
run "$H"
t "other rc stays exit 3" '[ $rc = 3 ]'
echo "passed $pass failed $fail"
[ "$fail" = 0 ]
