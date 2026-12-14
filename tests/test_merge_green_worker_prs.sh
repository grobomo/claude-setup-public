#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/merge-green-worker-prs (#324). Only gh, the
# reviewer, the protected-path checker and board are fake; the sweep
# runs the real self-merge-pr from a temp tools/ folder.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
H=0123456789abcdef0123456789abcdef01234567
H2=fedcba9876543210fedcba9876543210fedcba98
mkdir -p "$T/bin" "$T/tools" "$T/state"
cp "$D/tools/self-merge-pr" "$D/tools/merge-green-worker-prs" "$T/tools/"
cat >"$T/tools/check-protected-paths" <<'EOF'
#!/bin/bash
rc=0
while read -r f; do
  case "$f" in .github/*|tools/review-worker-pr) echo "protected: $f"; rc=1 ;; esac
done
exit $rc
EOF
cat >"$T/tools/review-worker-pr" <<EOF
#!/bin/bash
echo "\$1" >>"$T/review.calls"
cat "$T/review.out"
exit \$(cat "$T/review.rc")
EOF
cat >"$T/board" <<EOF
#!/bin/bash
echo "\$*" >>"$T/board.log"
EOF
# gh: pr list -> list.json; per-PR files pr-N.json, checks-N.json, files-N.json
cat >"$T/bin/gh" <<EOF
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$1 \$2" in
  "pr list") cat "$T/list.json"; exit \$(cat "$T/list.rc") ;;
  "pr view") cat "$T/pr-\$3.json" ;;
  "pr checks") cat "$T/checks-\$3.json" ;;
  "api --paginate") n=\${@: -1}; n=\${n%/files}; cat "$T/files-\${n##*/}.json" ;;
  "pr merge") exit 0 ;;
  "pr comment") exit \$(cat "$T/comment.rc") ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$T/bin/"* "$T/tools/"* "$T/board"
export PATH=$T/bin:$PATH REPO=o/p STATE_DIR=$T/state MERGE_BOARD_CMD=$T/board RETRY_GAP=600
SW=$T/tools/merge-green-worker-prs

# one PR 12 on card 324, everything green; edit per test
reset() {
  rm -f "$T"/gh.log "$T"/review.calls "$T"/board.log "$T"/state/*
  echo '[{"number":12,"headRefName":"claude3/324-x","headRefOid":"'$H'","isDraft":false,"mergeable":"MERGEABLE"}]' >"$T/list.json"
  echo 0 >"$T/list.rc"
  echo '{"state":"OPEN","isDraft":false,"headRefName":"claude3/324-x","headRefOid":"'$H'"}' >"$T/pr-12.json"
  echo '[{"name":"scan","bucket":"pass"}]' >"$T/checks-12.json"
  echo '[[{"filename":"tools/new-tool"}]]' >"$T/files-12.json"
  printf 'verdict: no-blocking-findings\nfile: /r/pr-12-%s.md\n' "${H:0:12}" >"$T/review.out"
  echo 0 >"$T/review.rc"
  echo 0 >"$T/comment.rc"
}
go() { out=$("$SW" 2>&1); rc=$?; }
merged() { grep -q '^pr merge' "$T/gh.log" 2>/dev/null; }
commented() { grep -c '^pr comment' "$T/gh.log" 2>/dev/null; }
reviews() { [ -f "$T/review.calls" ] && wc -l <"$T/review.calls" || echo 0; }

reset; go
t "green: exit 0" '[ $rc = 0 ]'
t "green: squash, head pinned" 'grep -qx "pr merge 12 -R o/p --squash --match-head-commit $H" "$T/gh.log"'
t "green: board verify 324" 'grep -qx "verify 324" "$T/board.log"'
t "green: plain log line" 'grep -q "^merge-sweep: PR 12 (card 324) merged" <<<"$out"'
t "green: no comment" '[ "$(commented)" = 0 ]'

reset; echo '[{"name":"a","bucket":"pass"},{"name":"b","bucket":"pending"}]' >"$T/checks-12.json"; go
t "pending CI: not merged, no verify" '! merged && [ ! -e "$T/board.log" ]'
t "pending CI: log line, no comment, no review" 'grep -q "CI is pending" <<<"$out" && [ "$(commented)" = 0 ] && [ "$(reviews)" = 0 ]'
echo '[{"name":"a","bucket":"pass"},{"name":"b","bucket":"pass"}]' >"$T/checks-12.json"; go
t "pending then green (next tick): merged" 'merged'

reset; echo '[{"name":"a","bucket":"fail"}]' >"$T/checks-12.json"; go
t "red CI: not merged, no comment" '! merged && [ "$(commented)" = 0 ] && grep -q "CI is red" <<<"$out"'

reset; sed -i 's/MERGEABLE/CONFLICTING/' "$T/list.json"; go
t "DIRTY: not merged, no gate run" '! merged && ! grep -q "^pr checks" "$T/gh.log"'
t "DIRTY: says it goes back to the worker" 'grep -q "conflict.*rebase" <<<"$out" && [ "$(commented)" = 0 ]'

reset; echo '[[{"filename":"tools/review-worker-pr"}]]' >"$T/files-12.json"; go
t "protected: not merged, one comment" '! merged && [ "$(commented)" = 1 ] && grep -q "protected path" <<<"$out"'
t "protected: comment is fixed text" 'grep -q "^pr comment 12 -R o/p --body Merge sweep: this PR changes a protected path" "$T/gh.log" && ! grep -q "review-worker-pr" <(grep "^pr comment" "$T/gh.log")'
go; go
t "protected: 3 ticks, same head: still 1 comment" '[ "$(commented)" = 1 ]'
# a new push = a new try
sed -i "s/$H/$H2/" "$T/list.json" "$T/pr-12.json"; go
t "protected: new head: commented again" '[ "$(commented)" = 2 ]'

reset; printf 'verdict: changes\nfile: /r/pr-12-%s.md\n' "${H:0:12}" >"$T/review.out"; go
t "review blocking: not merged, one comment" '! merged && [ "$(commented)" = 1 ] && grep -q "review says no" <<<"$out"'
go; go
t "review blocking: same head: 1 comment, 1 review (no model call repeat)" '[ "$(commented)" = 1 ] && [ "$(reviews)" = 1 ]'
sed -i "s/$H/$H2/" "$T/list.json" "$T/pr-12.json"
printf 'verdict: no-blocking-findings\nfile: /r/pr-12-%s.md\n' "${H2:0:12}" >"$T/review.out"; go
t "review blocking: fixed push, now clean: merged" 'merged'

reset; echo 1 >"$T/comment.rc"; echo '[[{"filename":".github/x"}]]' >"$T/files-12.json"; go; echo 0 >"$T/comment.rc"; go
t "comment failed: tried again next tick, then once" '[ "$(commented)" = 2 ]'
go
t "comment posted: no third" '[ "$(commented)" = 2 ]'

reset; echo 2 >"$T/review.rc"; go; go
t "review rc 2: retried only after RETRY_GAP" '[ "$(reviews)" = 1 ] && [ "$(commented)" = 0 ] && ! merged'
RETRY_GAP=0 go
t "review rc 2: retried when the gap is over" '[ "$(reviews)" = 2 ]'

# who is judged
reset; sed -i 's#claude3/324-x#evil/324-x#' "$T/list.json"; go
t "no claudeN/ prefix: ignored" '! merged && [ "$(reviews)" = 0 ] && ! grep -q "^pr view" "$T/gh.log"'
reset; sed -i 's/"isDraft":false/"isDraft":true/' "$T/list.json"; go
t "draft: ignored" '! merged && ! grep -q "^pr view" "$T/gh.log"'
reset
# list says claude3, but PR view says another branch: self-merge refuses
sed -i 's#claude3/324-x#claude4/324-x#' "$T/pr-12.json"; go
t "branch owner differs at merge time: not merged" '! merged'

reset; sed -i 's#claude3/#claude4/#' "$T/list.json" "$T/pr-12.json"; go
t "other worker (claude4): judged by its own prefix, merged" 'merged'

reset; echo 1 >"$T/list.rc"; go
t "cannot list: exit 2" '[ $rc = 2 ] && ! merged'
reset; : >"$T/state/STOP-ALL"; go
t "STOP-ALL: nothing done" '[ $rc = 0 ] && [ ! -e "$T/gh.log" ]'
reset; REPO='bad repo' go
t "bad repo: exit 2" '[ $rc = 2 ]'

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
