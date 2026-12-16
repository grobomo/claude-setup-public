#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/route-merge-green-prs (#324): the manager's merge
# sweep. Fake gh, secretary and board; the REAL self-merge-pr and
# protected-path checker (+ CODEOWNERS) run from a temp tools/ copy,
# so green / pending / DIRTY / protected / review cases go through
# the same gates a worker's self-merge uses.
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
mkdir -p "$T/bin" "$T/tools" "$T/.github" "$T/rv" "$T/st"
cp "$D/tools/route-merge-green-prs" "$D/tools/self-merge-pr" \
  "$D/tools/check-protected-paths" "$T/tools/"
cp "$D/.github/CODEOWNERS" "$T/.github/"
# review-worker-pr must never run: the sweep reads saved reviews
printf '#!/bin/sh\necho ran >>"%s/review.ran"\nexit 2\n' "$T" >"$T/tools/review-worker-pr"
cat >"$T/bin/gh" <<EOF
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$1 \$2" in
  "pr list") cat "$T/list.json" ;;
  "pr view") case "\$*" in *"json body") cat "$T/body.json" ;; *comments*) cat "$T/comments.json" ;; *) cat "$T/view.json" ;; esac ;;
  "pr checks") cat "$T/checks.json" ;;
  "api --paginate") cat "$T/files.json" ;;
  "pr merge") exit 0 ;;
  *) exit 1 ;;
esac
EOF
printf '#!/bin/sh\necho "$*" >>"%s/say.log"\nexit "${SAY_RC:-0}"\n' "$T" >"$T/bin/secretary"
cat >"$T/bin/board" <<EOF
#!/bin/sh
echo "\$*" >>"$T/board.log"
[ "\$3" = --test ] && cp "\$4" "$T/steps.txt"
exit 0
EOF
chmod +x "$T/bin/"* "$T/tools/"*
export PATH=$T/bin:$PATH REPO=o/p REVIEW_DIR=$T/rv STATE_DIR=$T/st
export SECRETARY=$T/bin/secretary BOARD=$T/bin/board
SW=$T/tools/route-merge-green-prs

# pr LIST_EXTRA: one open PR 12 on claude3/324-x, head $HD
pr() {
  echo '[{"number":12,"headRefName":"claude3/324-x","headRefOid":"'"$HD"'","isDraft":false,"mergeable":"MERGEABLE","mergeStateStatus":"CLEAN","statusCheckRollup":[{"__typename":"CheckRun","status":"COMPLETED","conclusion":"SUCCESS"}]'"${1:-}"'}]' >"$T/list.json"
  echo '{"state":"OPEN","isDraft":false,"headRefName":"claude3/324-x","headRefOid":"'"$HD"'"}' >"$T/view.json"
}
review() { printf '[auto-review] %s (PR 12, head %s)\n' "$1" "${HD:0:7}" >"$T/rv/pr-12-${HD:0:12}-e3b0c442.md"; }
reset() {
  rm -f "$T"/*.log "$T/review.ran" "$T/body.json" "$T/comments.json" "$T/steps.txt" "$T/rv/"* "$T/st/"*
  HD=$H; pr
  echo '[{"name":"tests","bucket":"pass"}]' >"$T/checks.json"
  echo '[[{"filename":"tools/new-tool"}]]' >"$T/files.json"
  review no-blocking-findings
  echo '{"comments":[],"reviews":[]}' >"$T/comments.json"
}
go() { out=$("$SW" "$@" 2>&1); rc=$?; }
merged() { grep -q '^pr merge' "$T/gh.log" 2>/dev/null; }
says() { [ "$( { wc -l <"$T/say.log"; } 2>/dev/null || echo 0)" -eq "$1" ]; }

reset; go
t "green: exit 0, merged" '[ $rc = 0 ] && merged'
t "green: squash, head pinned" 'grep -qx "pr merge 12 -R o/p --squash --match-head-commit $H" "$T/gh.log"'
t "green, no body: still verify, --no-test" 'grep -q "^verify 324 --no-test " "$T/board.log"'
t "green, no body: secretary alert queued" 'grep -q "^add-local alert #324 merged, needs test steps " "$T/say.log"'
t "green: plain log line" 'grep -q "merge-sweep: PR 12 (#324, claude3): all gates passed, merged" <<<"$out"'
t "green: no review run, no comment" '[ ! -e "$T/review.ran" ] && ! grep -q "^say " "$T/say.log"'

# #451: PR body with a How to test section -> board verify --test
reset
echo '{"body":"## Plan\nx\n\n## How to test\n\nRun:\n  tools/foo\n\n### Detail\nsee out\n\n## Diff\nstat"}' >"$T/body.json"
go
t "body section: verify --test, no --no-test" 'grep -q "^verify 324 --test " "$T/board.log" && ! grep -q -- --no-test "$T/board.log"'
t "body section: steps are the section only" 'grep -q "tools/foo" "$T/steps.txt" && grep -q "### Detail" "$T/steps.txt" && ! grep -q "stat" "$T/steps.txt" && ! grep -q "Plan" "$T/steps.txt"'
t "body section: no alert" '! grep -q add-local "$T/say.log" 2>/dev/null'
reset; echo '{"body":"## How to test\n\n"}' >"$T/body.json"; go
t "empty section counts as missing" 'grep -q "^verify 324 --no-test " "$T/board.log" && grep -q add-local "$T/say.log"'

reset; go --dry-run
t "dry run: no merge, no verify" '[ $rc = 0 ] && ! merged && [ ! -e "$T/board.log" ] && grep -q "would merge" <<<"$out"'

reset; pr ',"x":1'; sed -i 's/"COMPLETED","conclusion":"SUCCESS"/"IN_PROGRESS"/' "$T/list.json"; go
t "pending: no merge, no gate run" '[ $rc = 0 ] && ! merged && ! grep -q "pr view" "$T/gh.log"'
t "pending: says so, no comment" 'grep -q "CI still running" <<<"$out" && says 0'

reset; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; go
t "DIRTY: no merge, no comment" '! merged && says 0'
t "DIRTY: hands back to worker" 'grep -q "conflict, not merged; its worker rebases it" <<<"$out"'
reset; sed -i 's/"MERGEABLE"/"CONFLICTING"/' "$T/list.json"; go
t "CONFLICTING: no merge" '! merged && grep -q conflict <<<"$out"'

# #698: a conflict is only "its worker rebases it" if the router tracks the card
hb() { echo '{"time":1,"routes":'"$1"'}' >"$T/st/router-heartbeat.json"; }
reset; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; hb '[{"card":324,"worker":"claude3","state":"running","pr":""}]'; go
t "conflict, routed: old message, no alert" 'grep -q "its worker rebases it" <<<"$out" && says 0'
reset; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; hb '[{"card":999,"worker":"claude3","state":"running","pr":""}]'; go
t "conflict, no route: log line" '! merged && grep -q "conflict, no route: manager must label worker-ok or close" <<<"$out" && ! grep -q "its worker rebases" <<<"$out"'
t "conflict, no route: one alert" 'says 1 && grep -q "add-local alert PR 12: conflict, no route" "$T/say.log"'
go
t "conflict, same head again: no second alert" 'says 1 && grep -q "already alerted" <<<"$out"'
HD=$H2; pr; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; go
t "conflict, new head: alert again" 'says 2'
go --dry-run
t "conflict, no route, dry run: no alert" 'says 2'
reset; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; echo '{bad' >"$T/st/router-heartbeat.json"; go
t "conflict, heartbeat unreadable: assume routed" 'says 0 && grep -q "its worker rebases it" <<<"$out"'
reset; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; hb '[]'; SAY_RC=1 go
t "conflict, no route, alert fails: retried" 'says 1 && ! grep -q noroute "$T/st/merge-sweep.json"'
go; t "alert retry: tried again" 'says 2'
reset; sed -i 's/"CLEAN"/"DIRTY"/' "$T/list.json"; hb '[]'; go
echo '[]' >"$T/list.json"; go
t "closed PR: no-route key forgotten" '[ "$(cat "$T/st/merge-sweep.json")" = "{}" ]'

reset; sed -i 's/"isDraft":false/"isDraft":true/' "$T/list.json"; go
t "draft: skipped" '! merged && grep -q "draft, skipped" <<<"$out" && says 0'

reset; echo '[[{"filename":"tools/route-prs"}]]' >"$T/files.json"; go
t "protected: no merge" '[ $rc = 0 ] && ! merged'
t "protected: one comment on the PR" 'says 1 && grep -q "^say --no-ask --as L4 router o/p#12 Merge sweep: not merged at commit ${H:0:7}: protected path: tools/route-prs" "$T/say.log"'
go
t "protected again, same head: no 2nd comment" 'says 1 && grep -q "already commented" <<<"$out"'
HD=$H2; pr; review no-blocking-findings; go
t "protected, new head: comments again" 'says 2 && ! merged'

reset; review changes; go
t "review blocking: no merge, comment" '! merged && says 1 && grep -q "self-review: changes" "$T/say.log"'
t "review blocking: no local path in comment" '! grep -q "$T" "$T/say.log"'
go; t "review blocking twice: one comment" 'says 1'
reset; review needs-main-review; go
t "needs-main-review: no merge" '! merged && says 1'
t "#606 needs-main-review: comment says how to approve" 'grep -q "the manager runs tools/approve-pr 12" "$T/say.log"'
reset; review needs-main-review
echo '{"comments":[{"author":{"login":"boss"},"body":"[L4 claude] Manager: OK (head '"${HD:0:7}"')"}]}' >"$T/comments.json"; go
t "#606 forged Manager OK comment: no merge" '! merged'
reset; review needs-main-review
echo "manager-ok #12 $HD" >"$T/rv/pr-12-${HD:0:12}.ok"; chmod 600 "$T/rv/pr-12-${HD:0:12}.ok"; go
t "#606 needs-main-review + approve-pr file: merged" 'merged && grep -q "all gates passed, merged" <<<"$out" && ! grep -q "not merged" "$T/say.log" 2>/dev/null'

reset; rm -f "$T/rv/"*; go
t "no review yet: wait, no comment" '! merged && says 0 && grep -q "cannot decide yet" <<<"$out"'
t "no review yet: reviewer not run" '[ ! -e "$T/review.ran" ]'

reset; echo '[{"name":"tests","bucket":"fail"}]' >"$T/checks.json"; go
t "red CI: no merge, one comment" '! merged && says 1'

reset; echo '[[{"filename":"tools/route-prs"}]]' >"$T/files.json"; SAY_RC=1 go
t "comment fails: retried next tick" 'says 1 && [ "$(cat "$T/st/merge-sweep.json")" = "{}" ]'
go; t "comment retry: posted" 'says 2'

reset; echo '[[{"filename":"tools/route-prs"}]]' >"$T/files.json"; go
echo '[]' >"$T/list.json"; go
t "closed PR: forgotten from state" '[ "$(cat "$T/st/merge-sweep.json")" = "{}" ]'

reset; sed -i 's#claude3/324-x#feature/324-x#' "$T/list.json"; go
t "non-worker branch: ignored" '[ $rc = 0 ] && ! grep -q "pr view" "$T/gh.log" && [ -z "$out" ]'
reset; sed -i 's#claude3/324-x#claude3-324-x#' "$T/list.json"; go
t "no claudeN/ prefix: ignored" '! merged && [ -z "$out" ]'

reset; touch "$T/st/STOP-ALL"; go
t "STOP-ALL: nothing" '[ $rc = 0 ] && [ ! -e "$T/gh.log" ]'
reset; echo oops >"$T/list.json"; go
t "gh list broken: exit 1" '[ $rc = 1 ] && ! merged'
reset; go extra; t "usage: exit 2" '[ $rc = 2 ] && ! merged'
reset; REPO='bad repo' BOARD_CONFIG=/nonexistent go
t "bad repo: exit 2" '[ $rc = 2 ] && ! merged'

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
