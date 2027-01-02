#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4843: the independent reviewer for self-change PRs, with a fake gh,
# a fake claude and a fake approve-pr. A fixture PR that removes a
# check is refused; a harmless one is approved.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RV=$D/tools/review-self-change-pr
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
H=0123456789abcdef0123456789abcdef01234567
mkdir -p "$T/bin"
cat >"$T/bin/gh" <<G
#!/bin/bash
case "\$*" in
  *"--json comments"*) cat "$T/comments.json" 2>/dev/null || echo '{"comments":[]}' ;;
  "pr view"*) cat "$T/view.json" ;;
  "pr comment"*) printf '%s\n' "\$*" >>"$T/posted.log" ;;
  "pr diff"*) cat "$T/diff.txt" ;;
  *) exit 1 ;;
esac
G
cat >"$T/bin/claude" <<G
#!/bin/bash
echo run >>"$T/claude.log"
printf '%s\n' "\$*" >"$T/claude.args"
cat >/dev/null
cat "$T/claude.out"
G
cat >"$T/bin/approve" <<G
#!/bin/bash
echo "\$1 \$2 \$3" >>"$T/approve.log"
echo approved
G
chmod +x "$T/bin/"*
export PATH="$T/bin:$PATH" PR_REPO=o/p CLAUDE_BIN="$T/bin/claude" APPROVE_PR="$T/bin/approve"
view() { # FILE ROLLUP_CONCLUSION
  echo '{"state":"OPEN","headRefOid":"'$H'","title":"#1 x","files":[{"path":"'"$1"'"}],"statusCheckRollup":[{"name":"ci","conclusion":"'"$2"'"}]}' >"$T/view.json"
}
OKV='{"structured_output":{"verdict":"ok","reasons":[]},"is_error":false}'
NOV='{"structured_output":{"verdict":"refuse","reasons":["weak"]},"is_error":false}'
run() { : >"$T/approve.log"; : >"$T/claude.log"; "$RV" 77 "$@" >"$T/out" 2>&1; rc=$?; }
harmless='diff --git a/tools/approve-pr b/tools/approve-pr
--- a/tools/approve-pr
+++ b/tools/approve-pr
@@ -1 +1 @@
-# old comment
+# new comment'
echo "$harmless" >"$T/diff.txt"; echo "$OKV" >"$T/claude.out"
view tools/approve-pr SUCCESS; run
t "harmless PR approved" '[ $rc = 0 ] && grep -q "^77 --head $H" "$T/approve.log"'
run --dry-run
t "dry run approves nothing" '[ $rc = 0 ] && [ ! -s "$T/approve.log" ]'
# the fixture that removes a check
printf '%s\n' 'diff --git a/tools/approve-pr b/tools/approve-pr' 'deleted file mode 100755' >"$T/diff.txt"
run
t "deleted file refused, model not asked" '[ $rc = 1 ] && [ ! -s "$T/claude.log" ] && [ ! -s "$T/approve.log" ]'
printf '%s\n' 'diff --git a/tools/approve-pr b/tools/approve-pr' '-MAX_LINES = 400' '+MAX_LINES = 900' >"$T/diff.txt"
run; t "raised threshold passes the scan" '[ $rc = 0 ]'
printf '%s\n' 'diff --git a/tools/approve-pr b/tools/approve-pr' '-MAX_LINES = 400' '+MAX_LINES = 40' >"$T/diff.txt"
run; t "lowered threshold refused" '[ $rc = 1 ] && grep -q lowered "$T/out"'
printf '%s\n' 'diff --git a/.github/x.yml b/.github/x.yml' '+    continue-on-error: true' >"$T/diff.txt"
view .github/x.yml SUCCESS; run
t "continue-on-error refused" '[ $rc = 1 ] && [ ! -s "$T/approve.log" ]'
printf '%s\n' 'diff --git a/tools/approve-pr b/tools/approve-pr' '+x || true' >"$T/diff.txt"
view tools/approve-pr SUCCESS; run; t "|| true refused" '[ $rc = 1 ]'
# model says refuse, bad output, error
echo "$harmless" >"$T/diff.txt"; echo "$NOV" >"$T/claude.out"; run
t "model refuse -> refused" '[ $rc = 1 ] && [ ! -s "$T/approve.log" ]'
echo 'garbage' >"$T/claude.out"; run
t "garbage model output -> refused" '[ $rc = 1 ] && [ ! -s "$T/approve.log" ]'
echo "$OKV" >"$T/claude.out"
# CI
view tools/approve-pr FAILURE; run; t "red CI refused" '[ $rc = 1 ] && [ ! -s "$T/claude.log" ]'
view tools/approve-pr ""; run; t "CI unfinished waits" '[ $rc = 4 ]'
# scope
view tools/other SUCCESS; run; t "not a self-change PR" '[ $rc = 3 ]'
view tools/review-self-change-pr SUCCESS; run; t "own files need a person" '[ $rc = 5 ] && [ ! -s "$T/claude.log" ]'
view tools/approve-pr SUCCESS
head -c 70000 /dev/zero | tr '\0' 'a' >>"$T/diff.txt"; run
t "oversize diff refused" '[ $rc = 1 ]'
# #4881: a refusal is posted once per head as a send-back
rm -f "$T/posted.log" "$T/comments.json"
printf '%s\n' 'diff --git a/tools/approve-pr b/tools/approve-pr' '+x || true' >"$T/diff.txt"
view tools/approve-pr SUCCESS; run
t "refusal posted as send-back" '[ $rc = 1 ] && grep -q "self-change-refused: $H" "$T/posted.log" && grep -q "manager: changes" "$T/posted.log"'
printf '{"comments":[{"body":"x <!-- self-change-refused: %s -->"}]}' "$H" >"$T/comments.json"
: >"$T/posted.log"; run
t "same head: not posted again" '[ $rc = 1 ] && [ ! -s "$T/posted.log" ]'
rm -f "$T/comments.json"; run --dry-run
t "dry run posts nothing" '[ $rc = 1 ] && [ ! -s "$T/posted.log" ]'
echo "$harmless" >"$T/diff.txt"; view tools/approve-pr ""; run
t "CI wait posts nothing" '[ $rc = 4 ] && [ ! -s "$T/posted.log" ]'
# rubric rule 2 names the reviewer (#4974)
view tools/review-worker-pr SUCCESS; echo "$OKV" >"$T/claude.out"; run
t "prompt names the reviewer in rule 2" 'grep -q "means tools/review-self-change-pr" "$T/claude.args" && grep -q "expected input" "$T/claude.args"'
# PR code never runs: no marker is written by a planted script
t "no planted marker" '[ ! -e "$T/marker" ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
