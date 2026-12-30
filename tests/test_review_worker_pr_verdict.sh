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
mkdir -p "$T/bin" "$T/g"
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
export BOARD_CONFIG=$T/board.env REVIEW_DIR=$T/out ROUTE_OWNER=owner
export REFUSALS_LOG=$T/ref.jsonl ROUTE_OUT=$T/routes
export CLAUDE_BIN=$T/bin/claude GRADE_CMD=$T/bin/grade EVIDENCE_CMD=/bin/true
export APPROVE_CMD=$T/bin/approve LOCAL_TESTS_CMD=$T/bin/ltests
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
  "pr view") cat "$T/pr.json" ;;
  "pr diff") printf 'diff --git a/x b/x\n+line\n' ;;
  "issue view") echo '{"title":"Card","body":"Body","comments":[]}' ;;
  "api user") echo owner ;;
  *) exit 1 ;;
esac
EOT
printf '#!/bin/bash\necho "grade 7/7"\n' >"$T/bin/grade"
printf '#!/bin/bash\necho ltests-run >>%s/lt.calls\nexit 0\n' "$T" >"$T/bin/ltests"
printf '#!/bin/bash\necho "$@" >%s/approve.args\n' "$T" >"$T/bin/approve"
printf '#!/bin/bash\ncat >/dev/null\necho x >>%s/claude.calls\ncat %s/claude.out\n' "$T" "$T" >"$T/bin/claude"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH
echo '{"is_error":false,"structured_output":{"verdict":"no-blocking-findings","fixes":[]}}' >"$T/claude.out"
run() {
  printf '{"number":12,"title":"#133 x","body":"design","headRefName":"claude2/133-x","headRefOid":"%s","state":"OPEN","files":[{"path":"wiki/queue/9.steps"},{"path":"modules/a.sh"}],"comments":[]}\n' "$1" >"$T/pr.json"
  rm -rf "$T/approve.args" "$T/claude.calls" "$T/lt.calls"
  "$RV" 12 >"$T/o" 2>"$T/e"; rc=$?
}
fx() { grep -h "" "$REVIEW_DIR"/pr-12-*.md 2>/dev/null; }

steps "$SHA"; H=$(head_of good)
run "$H"
t "approve: ok verdict via approve-pr" '[ $rc = 0 ] && grep -qx "verdict: no-blocking-findings" "$T/o" && grep -q "^12 --head ${H:0:12}" "$T/approve.args"'
t "approve: kept tests ran, log kept" '[ -s "$T/lt.calls" ] && [ -e "$REVIEW_DIR/pr-12-${H:0:12}.tests.log" ]'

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

printf '#!/bin/bash\necho FAIL boom\nexit 1\n' >"$T/bin/ltests"
rm "$T/g/modules/a.sh"; echo 'echo hi' >"$T/g/modules/a.sh"
steps "$SHA"; H=$(head_of redtests)
run "$H"
t "failing local tests: changes" 'grep -qx "verdict: changes" "$T/o" && fx | grep -q "run-local-tests fails"'

echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
