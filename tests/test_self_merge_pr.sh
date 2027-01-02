#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/self-merge-pr (#286) with a fake gh and a fake
# self-review. The tool runs from a copy in a temp tools/ folder, so
# the checker and reviewer next to it are the ones under test.
# Protected-path checker: the real one (+ real CODEOWNERS) when this
# tree has it (#285), else a fake that knows two guard paths.
set -u
export REVIEW_GATE=block  # old gate-4 cases; #948 cases unset it
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
H=0123456789abcdef0123456789abcdef01234567
mkdir -p "$T/bin" "$T/tools" "$T/.github"
cp "$D/tools/self-merge-pr" "$D/tools/card_blocked.py" "$D/tools/board_repo.py" "$T/tools/"
CK=$D/tools/check-protected-paths
if [ -x "$CK" ] && [ -f "$D/.github/CODEOWNERS" ]; then
  cp "$CK" "$T/tools/"
  cp "$D/.github/CODEOWNERS" "$D/.github/protected-tier-p" "$T/.github/"
  echo "checker: real (tools/check-protected-paths)"
else
  cat >"$T/tools/check-protected-paths" <<'EOF'
#!/bin/bash
rc=0
while read -r f; do
  case "$f" in
    .github/*|tools/hand-merge-pr)
      echo "protected: $f"; rc=1 ;;
    tools/route-*) echo "tier-p: $f"; [ $rc = 1 ] || rc=4 ;;
  esac
done
exit $rc
EOF
  echo "checker: fake (#285 not in this tree)"
fi
cat >"$T/tools/review-worker-pr" <<EOF
#!/bin/bash
echo "\$* REPO=\$REPO" >"$T/review.args"
cat "$T/review.out"
[ -f "$T/review.err" ] && cat "$T/review.err" >&2
exit \$(cat "$T/review.rc")
EOF
cat >"$T/bin/gh" <<EOF
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$*" in "api repos/"*"/labels?per_page=100") cat "$T/labels.json" 2>/dev/null || echo '[]'; exit 0 ;; esac
case "\$1 \$2" in
  "api repos/"*/check-runs*) cat "$T/runs.json" ;;
  "api repos/"*/status) cat "$T/status.json" ;;
  "api repos/"*/pulls/[0-9]*) sed 's/^{/{"title":"#286 x",/' "$T/pr.json"; if [ -f "$T/view.err" ]; then cat "$T/view.err" >&2; exit 1; fi ;;
  "pr view") python3 -I -c 'import json,sys;t=open(sys.argv[1]).read();d=json.loads(t) if t.startswith("{") else 0;print(json.dumps({"state":d["state"].upper(),"headRefOid":d["head"]["sha"],"title":"#286 x"}) if d else t)' "$T/pr.json" ;;
  "api repos/"*/commits/*) cat "$T/commit.json" 2>/dev/null || echo '{"commit":{"committer":{"date":"2020-01-01T00:00:00Z"}}}' ;;
  "api user") cat "$T/login" ;;
  "api --paginate") case "\$4" in */comments*) cat "$T/issuecomments.json" 2>/dev/null || echo "[[]]" ;; *check-runs*) cat "$T/runs.json" ;; *) cat "$T/files.json" ;; esac ;;
  "pr merge") exit \$(cat "$T/merge.rc") ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$T/bin/"* "$T/tools/"*
export STATE_DIR=$T/state
export REPO=o/board BOARD_CONFIG=/dev/null PATH=$T/bin:$PATH PR_REPO=o/p LOGNAME=intruder USER=intruder
ME=$(id -un)  # the real uid counts, never LOGNAME/USER
SM=$T/tools/self-merge-pr

# runs NAME=CONCLUSION...: one REST check-runs page (#1374);
# CONCLUSION "pending" = a run still in progress
runs() {
  local s="" x j
  for x in "$@"; do
    case ${x#*=} in
      pending) j='"status":"in_progress","conclusion":null' ;;
      *) j='"status":"completed","conclusion":"'"${x#*=}"'"' ;;
    esac
    s="$s${s:+,}{\"name\":\"${x%%=*}\",$j}"
  done
  echo "[{\"total_count\":$#,\"check_runs\":[$s]}]" >"$T/runs.json"
}
# reset: every gate green
reset() {
  rm -f "$T/gh.log" "$T/review.args"
  echo '{"state":"open","draft":false,"head":{"ref":"'"$ME"'/286-x","sha":"'$H'"}}' >"$T/pr.json"
  runs scan=success wiki=skipped
  echo '{"state":"pending","statuses":[]}' >"$T/status.json"
  echo '[[{"filename":"tools/new-tool"},{"filename":"wiki/x.md"}]]' >"$T/files.json"
  printf 'verdict: no-blocking-findings\nfile: /r/pr-12-%s-e3b0c442.md\n' "${H:0:12}" >"$T/review.out"
  echo 0 >"$T/review.rc"; rm -f "$T/review.err"
  echo 0 >"$T/merge.rc"
  echo '{"comments":[],"reviews":[]}' >"$T/comments.json"
  echo boss >"$T/login"
}
# go ARGS: run, keep output in $out and exit code in $rc
go() { out=$("$SM" "$@" 2>&1); rc=$?; }
merged() { grep -q '^pr merge' "$T/gh.log" 2>/dev/null; }
reviewed() { [ -f "$T/review.args" ]; }

reset; echo '[{"name":"blocked"}]' >"$T/labels.json"; go 12
t "#2541 blocked card: exit 1" '[ $rc = 1 ]'
t "#2541 blocked card: says so" 'grep -q "not merged: card #286 is blocked, not merged" <<<"$out"'
t "#2541 blocked card: no pr merge" '! merged'
reset; echo 'junk' >"$T/labels.json"; go 12
t "#2541 unreadable labels: refused" 'grep -q "cannot read its labels (fail closed)" <<<"$out" && ! merged'
rm -f "$T/labels.json"
reset; go 12
t "green: exit 0" '[ $rc = 0 ]'
t "green: merged" 'grep -q "^merged: PR 12" <<<"$out"'
t "green: squash + head pinned" 'grep -qx "pr merge 12 -R o/p --squash --match-head-commit $H" "$T/gh.log"'
t "green: six gates ok (#2584 send-back)" '[ "$(grep -c "^gate .*: ok" <<<"$out")" = 6 ]'
t "green: review got REPO" 'grep -qx "12 REPO=o/p" "$T/review.args"'
t "green: names the grade" 'grep -q "grade-worker-pr 12" <<<"$out"'

reset; go --dry-run 12
t "dry run: exit 0, no merge" '[ $rc = 0 ] && ! merged'
t "dry run: says would merge" 'grep -q "would be merged" <<<"$out"'

reset; go; t "usage: exit 4" '[ $rc = 4 ] && ! merged'
reset; go 12x; t "usage: not a number" '[ $rc = 4 ]'
reset; PR_REPO='bad repo' go 12
t "bad REPO: exit 2" '[ $rc = 2 ] && ! merged'

# #714: board.env REPO is the card repo; the PR repo is PUBLIC_REPO
printf 'REPO=o/cards\nPUBLIC_REPO=x/pub\n' >"$T/b714.env"
reset; PR_REPO='' REPO=other/board BOARD_CONFIG=$T/b714.env go --dry-run 12
t "#714 REPO ignored: board.env PUBLIC_REPO" '[ $rc = 0 ] && grep -qx "api repos/x/pub/pulls/12" "$T/gh.log" && ! grep -q "other/board" "$T/gh.log"'
reset; PR_REPO='' REPO=other/board PUBLIC_REPO=x/env BOARD_CONFIG=$T/b714.env go --dry-run 12
t "#714 env PUBLIC_REPO beats board.env" 'grep -qx "api repos/x/env/pulls/12" "$T/gh.log"'
reset; echo "Could not resolve to a PullRequest" >"$T/view.err"; go 12; rm -f "$T/view.err"
t "#714 gh failure names the repo" '[ $rc = 2 ] && grep -q "gh api repos/o/p/pulls/12 failed: Could not resolve" <<<"$out"'

# gate 1: the PR
reset; sed -i 's/"open"/"closed"/' "$T/pr.json"; go 12
t "closed PR: exit 1, no merge" '[ $rc = 1 ] && ! merged'
reset; sed -i 's/"draft":false/"draft":true/' "$T/pr.json"; go 12
t "draft: exit 1, no merge" '[ $rc = 1 ] && ! merged'
reset; sed -i "s#$ME/286-x#zz-other/286-x#" "$T/pr.json"; go 12
t "other worker's PR: exit 1" '[ $rc = 1 ] && ! merged'
t "other worker's PR: says why" 'grep -q "not a branch of $ME" <<<"$out"'
reset; sed -i "s#$ME/286-x#main#" "$T/pr.json"; go 12
t "non-worker branch: exit 1" '[ $rc = 1 ] && ! merged'
reset; sed -i "s#$ME/286-x#$ME/286-x/../y#" "$T/pr.json"; go 12
t "odd branch name: exit 1" '[ $rc = 1 ] && ! merged'
reset; sed -i "s/$H/abc/" "$T/pr.json"; go 12
t "no head sha: exit 2" '[ $rc = 2 ] && ! merged'

# gate 2: CI
reset; runs scan=failure; go 12
t "red CI: exit 1, no merge" '[ $rc = 1 ] && ! merged'
t "red CI: names the check" 'grep -q "scan=fail" <<<"$out"'
t "red CI: no review spent" '! reviewed'
reset; runs a=success b=pending; go 12
t "pending CI: exit 1, no merge" '[ $rc = 1 ] && ! merged'
reset; runs a=cancelled; go 12
t "cancelled CI: exit 1" '[ $rc = 1 ] && ! merged'
reset; runs; go 12
t "no checks: exit 1" '[ $rc = 1 ] && ! merged'
reset; echo oops >"$T/runs.json"; go 12
t "unreadable CI: exit 2" '[ $rc = 2 ] && ! merged'
reset; echo '{"state":"failure","statuses":[{"context":"ext","state":"failure"}]}' >"$T/status.json"; go 12
t "#1374 red commit status: exit 1" '[ $rc = 1 ] && ! merged && grep -q "ext=fail" <<<"$out"'
reset; echo '{"state":"pending","statuses":[{"context":"ext","state":"pending"}]}' >"$T/status.json"; go 12
t "#1374 pending commit status: exit 1" '[ $rc = 1 ] && ! merged'
reset; runs; echo '{"state":"success","statuses":[{"context":"ext","state":"success"}]}' >"$T/status.json"; go --dry-run 12
t "#1374 status-only green: exit 0" '[ $rc = 0 ]'
reset; runs a=success b=timed_out; go 12
t "#1374 timed_out run: fail" '[ $rc = 1 ] && grep -q "b=fail" <<<"$out"'
reset; go 12
t "#1374 CI read at the head sha" 'grep -q "^api --paginate --slurp repos/o/p/commits/$H/check-runs" "$T/gh.log" && grep -qx "api repos/o/p/commits/$H/status" "$T/gh.log"'
t "#1374 no GraphQL reads: only api calls + merge" '! grep -v "^api \|^pr merge " "$T/gh.log"'

# gate 3: protected paths
reset; echo '[[{"filename":"wiki/x.md"}],[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go 12
t "protected (page 2): exit 1" '[ $rc = 1 ] && ! merged'
t "protected: names the path" 'grep -q "protected path: tools/hand-merge-pr" <<<"$out"'
t "protected: PR body hint" 'grep -q "Protected path: needs the manager" <<<"$out"'
t "#4878 protected: hold line names verdict file, head and 0302" 'grep -q "auto-review verdict file pr-12-${H:0:12}-.*\.md (head ${H:0:7}) withholds the OK (decision 0302)" <<<"$out"'
t "#4878 protected: hold line keeps the 0068 ref" 'grep -q "decision 0068" <<<"$out"'
t "protected: no review spent" '! reviewed'
reset; echo '[[{"filename":"tools/x","previous_filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go 12
t "guard renamed away: exit 1" '[ $rc = 1 ] && ! merged'
reset; echo '[[{"filename":".github/workflows/a.yml"}]]' >"$T/files.json"; go 12
t "CI file: exit 1" '[ $rc = 1 ] && ! merged'
# #1552 tier P: process tools merge on green CI + a clean review,
# even with the advisory default; a changes review holds them.
TP='[[{"filename":"tools/route-prs"},{"filename":"wiki/x.md"}]]'
reset; echo "$TP" >"$T/files.json"; REVIEW_GATE='' go 12
t "#1552 tier P + clean review: merged" '[ $rc = 0 ] && merged && reviewed'
t "#1552 tier P: says the gate blocks" 'grep -q "tier P: review gate blocks" <<<"$out"'
t "#1560 tier P merge is logged (pr, sha)" 'grep -q "\"pr\": 12, \"sha\": \"$H\"" "$T/state/tier-p-merges.jsonl"'
rm -rf "$T/state"; reset; go 12
t "#1560 non-tier-P merge is not logged" 'merged && [ ! -e "$T/state/tier-p-merges.jsonl" ]'
reset; echo "$TP" >"$T/files.json"
printf 'verdict: changes\nfile: /r/pr-12-%s-e3b0c442.md\n' "${H:0:12}" >"$T/review.out"
REVIEW_GATE=advisory go 12
t "#1552 tier P + changes review: held" '[ $rc = 1 ] && ! merged && grep -q "self-review: changes" <<<"$out"'
reset; echo "$TP" >"$T/files.json"; runs scan=failure; REVIEW_GATE='' go 12
t "#1552 tier P + red CI: held" '[ $rc = 1 ] && ! merged'
reset; echo '[[{"filename":"tools/route-prs"},{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; REVIEW_GATE='' go 12
t "#1552 tier P + tier S: refused as S" '[ $rc = 1 ] && ! merged && grep -q "protected path: tools/hand-merge-pr" <<<"$out"'
reset; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; REVIEW_GATE='' go 12
t "#1552 tier S alone: still refused" '[ $rc = 1 ] && ! merged && ! reviewed'
reset; echo '[]' >"$T/files.json"; go 12
t "no files listed (#1837): exit 5, not merged" '[ $rc = 5 ] && ! merged && grep -q "already on main" <<<"$out"'
reset; echo '[]' >"$T/files.json"; runs scan=failure; go 12
t "#1837 empty PR, red CI: gate 2 says 1, not 5" '[ $rc = 1 ]'
reset; echo 'garbage' >"$T/files.json"; go 12
t "#1837 files read garbled: exit 2, not 5 (#1605)" '[ $rc = 2 ] && ! merged'
reset; mv "$T/tools/check-protected-paths" "$T/ck"; go 12
t "checker missing: exit 1" '[ $rc = 1 ] && ! merged'
t "checker missing: says #285" 'grep -q "#285" <<<"$out"'
mv "$T/ck" "$T/tools/check-protected-paths"
reset; cp "$T/tools/check-protected-paths" "$T/ck"
printf '#!/bin/sh\nexit 2\n' >"$T/tools/check-protected-paths"; go 12
t "checker error: exit 2" '[ $rc = 2 ] && ! merged'
cp "$T/ck" "$T/tools/check-protected-paths"

# gate 4: self-review
reset; printf 'verdict: changes\nfile: /r/pr-12-%s-e3b0c442.md\n' "${H:0:12}" >"$T/review.out"; go 12
t "review changes: exit 1" '[ $rc = 1 ] && ! merged'
reset; printf 'verdict: needs-main-review\nfile: /r/pr-12-%s-e3b0c442.md\n' "${H:0:12}" >"$T/review.out"; go 12
t "needs-main-review: exit 1" '[ $rc = 1 ] && ! merged'
reset; echo 2 >"$T/review.rc"; go 12
t "review failed: exit 2" '[ $rc = 2 ] && ! merged'
reset; echo 2 >"$T/review.rc"; printf 'a\nb\nc\nclaude timed out\n' >"$T/review.err"; go 12
t "#392 rc 2: stderr tail shown" 'grep -q "rc 2): b | c | claude timed out" <<<"$out" && ! grep -q "a |" <<<"$out"'
reset; echo 2 >"$T/review.rc"; go 12
t "#392 rc 2, silent: says no stderr" 'grep -q "(no stderr)" <<<"$out"'
reset; echo 3 >"$T/review.rc"; go 12
t "review refused: exit 2" '[ $rc = 2 ] && ! merged'
reset; printf 'verdict: no-blocking-findings\nfile: /r/pr-12-aaaaaaaaaaaa.md\n' >"$T/review.out"; go 12
t "review of old head: exit 2" '[ $rc = 2 ] && ! merged'
reset; : >"$T/review.out"; go 12
t "review says nothing: no merge" '[ $rc != 0 ] && ! merged'
reset; mv "$T/tools/review-worker-pr" "$T/rv"; go 12
t "reviewer missing: exit 1" '[ $rc = 1 ] && ! merged'
mv "$T/rv" "$T/tools/review-worker-pr"

# #324: --owner (manager merges for a worker) and --saved-review
RD=$T/reviews; export REVIEW_DIR=$RD; mkdir -p "$RD"
saved() { printf '[auto-review] %s (PR %s, head %s)\n' "$1" "${2:-12}" "${3:-${H:0:7}}" >"$RD/pr-12-${H:0:12}-e3b0c442.md"; }
w2() { sed -i "s#$ME/286-x#claude7/286-x#" "$T/pr.json"; }
reset; w2; go --owner claude7 12
t "owner: other account's PR merged" '[ $rc = 0 ] && merged'
reset; w2; go 12
t "no owner: claude7's PR refused" '[ $rc = 1 ] && ! merged'
reset; w2; go --owner claude8 12
t "owner: wrong worker refused" '[ $rc = 1 ] && ! merged && grep -q "not a branch of claude8" <<<"$out"'
reset; sed -i "s#$ME/286-x#286-x#" "$T/pr.json"; go --owner claude7 12
t "owner: no claudeN/ prefix refused" '[ $rc = 1 ] && ! merged'
reset; sed -i "s#$ME/286-x#main#" "$T/pr.json"; go --owner claude7 12
t "owner: main refused" '[ $rc = 1 ] && ! merged'
reset; go --owner main 12; t "owner main: usage" '[ $rc = 4 ] && ! merged'
reset; go --owner 'claude7/x' 12; t "owner odd: usage" '[ $rc = 4 ]'
reset; go --owner 12; t "owner no value: usage" '[ $rc = 4 ]'
# #635: the saved review is of head AND body: body edited since -> wait
reset; w2; saved no-blocking-findings
sed -i 's#"head"#"body":"edited","head"#' "$T/pr.json"; go --owner claude7 --saved-review 12
t "#635 body edited after the review: exit 2, not merged" '[ $rc = 2 ] && ! merged && grep -q "no saved review of the head commit and PR body" <<<"$out"'
reset; w2; saved no-blocking-findings; go --owner claude7 --saved-review 12
t "saved green: merged, no new review" '[ $rc = 0 ] && merged && ! reviewed'
reset; w2; saved no-blocking-findings; go --saved-review --owner claude7 --dry-run 12
t "flags any order, dry run" '[ $rc = 0 ] && ! merged'
reset; w2; rm -f "$RD"/*; go --owner claude7 --saved-review 12
t "saved missing: exit 2, no review run" '[ $rc = 2 ] && ! merged && ! reviewed'
reset; w2; saved changes; go --owner claude7 --saved-review 12
t "saved changes: exit 1" '[ $rc = 1 ] && ! merged && grep -q "self-review: changes" <<<"$out"'
reset; w2; saved needs-main-review; go --owner claude7 --saved-review 12
t "saved needs-main-review: exit 1" '[ $rc = 1 ] && ! merged'
reset; w2; saved no-blocking-findings 13; go --owner claude7 --saved-review 12
t "saved of other PR: exit 2" '[ $rc = 2 ] && ! merged'
reset; w2; saved no-blocking-findings 12 aaaaaaa; go --owner claude7 --saved-review 12
t "saved of other head: exit 2" '[ $rc = 2 ] && ! merged'
reset; w2; echo junk >"$RD/pr-12-${H:0:12}-e3b0c442.md"; go --owner claude7 --saved-review 12
t "saved junk: exit 2" '[ $rc = 2 ] && ! merged'
reset; w2; saved no-blocking-findings; runs a=pending; go --owner claude7 --saved-review 12
t "saved green, CI pending: exit 1" '[ $rc = 1 ] && ! merged'

# #606: a saved needs-main-review passes only on the manager's local
# approval file (tools/approve-pr), never on PR comment text.
# okf [MODE] [N] [HEAD40] [NAMEHEAD]: write the .ok file
okf() {
  local f="$RD/pr-${2:-12}-${4:-${H:0:12}}.ok"
  echo "manager-ok #${2:-12} ${3:-$H}" >"$f"; chmod "${1:-600}" "$f"
}
# cm KIND LOGIN BODY: one comment (or review) on the PR
cm() { python3 -c 'import json,sys; k,l,b=sys.argv[1:]; d={"comments":[],"reviews":[]}; d[k]=[{"author":{"login":l},"body":b}]; print(json.dumps(d))' "$@" >"$T/comments.json"; }
nmr() { reset; w2; rm -f "$RD"/*; saved needs-main-review; }
nmr; okf; go --owner claude7 --saved-review 12
t "#606 .ok for the head: merged" '[ $rc = 0 ] && merged && grep -q "gate self-review: ok" <<<"$out"'
nmr; cm comments boss "[L4 claude] Manager: OK (head ${H:0:7})"; go --owner claude7 --saved-review 12
t "#606 forged Manager OK comment, no .ok: not merged" '[ $rc = 1 ] && ! merged'
t "#606 comments are never read" '! grep -q comments "$T/gh.log"'
t "#606 refusal says how to approve" 'grep -q "the manager runs tools/approve-pr 12" <<<"$out"'
nmr; okf 600 12 aaaaaaa"${H:7}"; go --owner claude7 --saved-review 12
t "#606 .ok naming another head: not merged" '[ $rc = 1 ] && ! merged'
nmr; okf 600 12 "$H" aaaaaaaaaaaa; go --owner claude7 --saved-review 12
t "#606 .ok file of another head: not merged" '[ $rc = 1 ] && ! merged'
nmr; okf; echo "manager-ok #13 $H" >"$RD/pr-12-${H:0:12}.ok"; go --owner claude7 --saved-review 12
t "#606 .ok naming another PR: not merged" '[ $rc = 1 ] && ! merged'
nmr; okf 620; go --owner claude7 --saved-review 12
t "#606 .ok group-writable: not merged" '[ $rc = 1 ] && ! merged'
nmr; okf 602; go --owner claude7 --saved-review 12
t "#606 .ok world-writable: not merged" '[ $rc = 1 ] && ! merged'
nmr; okf 644; go --owner claude7 --saved-review 12
t "#606 .ok 0644 (read-only to others): merged" '[ $rc = 0 ] && merged'
nmr; okf; mv "$RD/pr-12-${H:0:12}.ok" "$T/real.ok"; ln -s "$T/real.ok" "$RD/pr-12-${H:0:12}.ok"; go --owner claude7 --saved-review 12
t "#606 .ok is a symlink: not merged" '[ $rc = 1 ] && ! merged'
rm -f "$T/real.ok"
# #2204: a send-back newer than the .ok refuses the merge
sb() { printf '[[{"body":"%s","created_at":"%s"},{"body":"[L4 claude] note\\n<!-- manager: changes -->","created_at":"%s"}]]' "$1" "$2" "$3" >"$T/issuecomments.json"; }
nmr; okf; rm -f "$T/issuecomments.json"; touch -d '2026-12-22 19:06:25Z' "$RD/pr-12-${H:0:12}.ok"
sb '[L4 claude] ok' 2026-12-22T19:00:00Z 2026-12-22T19:06:51Z; go --owner claude7 --saved-review 12
t "#2204 send-back newer than the .ok: not merged, reason printed" '[ $rc = 1 ] && ! merged && grep -q "sent PR 12 back" <<<"$out"'
sb '[L4 claude] ok' 2026-12-22T19:00:00Z 2026-12-22T19:05:00Z; go --owner claude7 --saved-review 12
t "#2204 send-back older than the .ok: merged" '[ $rc = 0 ] && merged'
printf '[[{"body":"[L4 claude] note\\n<!-- manager: changes -->","created_at":"2026-12-22T19:06:51Z"},{"body":"[L4 claude] fixed","created_at":"2026-12-22T19:07:00Z"}]]' >"$T/issuecomments.json"; go --owner claude7 --saved-review 12
t "#2204 newest [L4 claude] comment is not a send-back: merged" '[ $rc = 0 ] && merged'
echo 'junk' >"$T/issuecomments.json"; go --owner claude7 --saved-review 12
t "#2204 comments unreadable: not merged" '[ $rc = 2 ] && grep -q "cannot read the PR comments" <<<"$out"'
rm -f "$T/issuecomments.json"
# #2584: no .ok (worker path): send-back vs head commit date
cd_() { echo '{"commit":{"committer":{"date":"'"$1"'"}}}' >"$T/commit.json"; }
wk() { reset; w2; rm -f "$RD"/*; unset REVIEW_GATE; }
wk; cd_ 2026-12-22T19:00:00Z
sb '[L4 claude] ok' 2026-12-22T18:00:00Z 2026-12-22T19:06:51Z; go --owner claude7 --saved-review 12
t "#2584 worker PR, send-back newer than head: not merged" '[ $rc = 1 ] && ! merged && grep -q "sent PR 12 back" <<<"$out"'
cd_ 2026-12-22T19:10:00Z; go --owner claude7 --saved-review 12
t "#2584 push after the send-back: merged" '[ $rc = 0 ] && merged'
# #3322: a valid .ok counts in the send-back check on the worker path
okt() { okf; touch -d "$1" "$RD/pr-12-${H:0:12}.ok"; }
wk; cd_ 2026-12-22T19:00:00Z
sb '[L4 claude] ok' 2026-12-22T18:00:00Z 2026-12-22T19:06:51Z
okt 2026-12-22T19:08:00Z; go --owner claude7 --saved-review 12
t "#3322 worker PR, .ok of this head after the send-back: merged" '[ $rc = 0 ] && merged && grep -q "gate send-back: ok" <<<"$out"'
reset; w2; rm -f "$RD"/*; unset REVIEW_GATE; okf 600 12 "$H" aaaaaaaaaaaa; go --owner claude7 --saved-review 12
t "#3322 worker PR, .ok of another head: not merged" '[ $rc = 1 ] && ! merged && grep -q "sent PR 12 back" <<<"$out"'
reset; w2; rm -f "$RD"/*; unset REVIEW_GATE; okt 2026-12-22T19:03:00Z; go --owner claude7 --saved-review 12
t "#3322 worker PR, .ok before the send-back: not merged" '[ $rc = 1 ] && ! merged'
rm -f "$T/issuecomments.json" "$T/commit.json"; export REVIEW_GATE=block
# owner: chown needs root, so run the gate with getuid faked
nmr; okf; out=$(python3 -c 'import os,runpy,sys; u=os.getuid()+1; os.getuid=lambda:u; sys.argv=sys.argv[1:]; runpy.run_path(sys.argv[0], run_name="__main__")' "$SM" --owner claude7 --saved-review 12 2>&1); rc=$?
t "#606 .ok owned by another uid: not merged" '[ $rc = 1 ] && ! merged'
nmr; echo "manager-ok #12 $H junk" >"$RD/pr-12-${H:0:12}.ok"; chmod 600 "$RD/pr-12-${H:0:12}.ok"; go --owner claude7 --saved-review 12
t "#606 .ok with extra words: not merged" '[ $rc = 1 ] && ! merged'
reset; w2; saved changes; okf; go --owner claude7 --saved-review 12
t "#606 .ok does not lift changes" '[ $rc = 1 ] && ! merged'
nmr; okf; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go --owner claude7 --saved-review 12
t "#606 .ok does not lift protected" '[ $rc = 1 ] && ! merged && grep -q "protected path" <<<"$out"'
rm -f "$RD"/*
# #633: a refused auto-review + the .ok file passes; refused alone, or .ok alone with no review, does not
reset; w2; rm -f "$RD"/*; echo "empty or too long fix" >"$RD/pr-12-${H:0:12}-e3b0c442.refused"; okf; go --owner claude7 --saved-review 12
t "#633 refused + .ok: merged" '[ $rc = 0 ] && merged'
reset; w2; rm -f "$RD"/*; echo "empty or too long fix" >"$RD/pr-12-${H:0:12}-e3b0c442.refused"; go --owner claude7 --saved-review 12
t "#633 refused, no .ok: exit 2, says refused" '[ $rc = 2 ] && ! merged && grep -q "auto-review refused: empty" <<<"$out"'
reset; w2; rm -f "$RD"/*; okf; go --owner claude7 --saved-review 12
t "#633 .ok but no review and not refused: exit 2" '[ $rc = 2 ] && ! merged'
rm -f "$RD"/*

# #606: tools/approve-pr writes that file (0600), then a trail comment
cp "$D/tools/approve-pr" "$D/tools/claim_gate.py" "$D/tools/public_text.py" "$D/tools/card_blocked.py" "$D/tools/grade-worker-pr" "$T/tools/"
printf '#!/bin/bash\necho "$*" >>"%s/say.log"\nexit $(cat "%s/say.rc")\n' "$T" "$T" >"$T/bin/fake-secretary"
chmod +x "$T/bin/fake-secretary" "$T/tools/approve-pr"
AP() { out=$(SECRETARY=$T/bin/fake-secretary "$T/tools/approve-pr" "$@" 2>&1); rc=$?; }
OKF=$RD/pr-12-${H:0:12}.ok
reset; rm -f "$RD"/* "$T/say.log"; echo 0 >"$T/say.rc"; AP 12
t "approve-pr: exit 0, file written" '[ $rc = 0 ] && [ "$(head -1 "$OKF")" = "manager-ok #12 $H" ]'
t "approve-pr: file mode 0600" '[ "$(stat -c %a "$OKF")" = 600 ]'
t "approve-pr: trail comment as L4 claude" 'grep -qx "say o/p#12 --as L4 claude Manager: OK (head ${H:0:7})" "$T/say.log"'
w2; saved needs-main-review; go --owner claude7 --saved-review 12
t "approve-pr then sweep: merged" '[ $rc = 0 ] && merged'
reset; rm -f "$RD"/*; (umask 000; AP 12)
t "approve-pr under umask 000: still 0600" '[ "$(stat -c %a "$OKF")" = 600 ]'
reset; rm -f "$RD"/*; echo 1 >"$T/say.rc"; AP 12
t "approve-pr: trail fails -> exit 3, file stands" '[ $rc = 3 ] && [ -f "$OKF" ]'
echo 0 >"$T/say.rc"
reset; rm -f "$RD"/*; sed -i 's/"open"/"closed"/' "$T/pr.json"; AP 12
t "approve-pr: PR not open -> exit 1, no file" '[ $rc = 1 ] && [ ! -e "$OKF" ]'
reset; rm -f "$RD"/*; echo junk >"$T/pr.json"; AP 12
t "approve-pr: head unreadable -> exit 1" '[ $rc = 1 ] && [ -z "$(ls "$RD")" ]'
AP; t "approve-pr: no N -> usage" '[ $rc = 4 ]'
rm -f "$RD"/*

# the merge itself
reset; echo 1 >"$T/merge.rc"; go 12
t "merge refused (new push): exit 2" '[ $rc = 2 ] && grep -q "^not merged" <<<"$out"'
reset; w2; rm -f "$RD"/*; printf 'secret @ in a fix\n' >"$RD/pr-12-${H:0:12}-e3b0c442.refused"; go --owner claude7 --saved-review 12
t "#569 saved missing + .refused: reason named" '[ $rc = 2 ] && ! merged && grep -q "auto-review refused: secret @ in a fix" <<<"$out"'

# #948 (decision 0091): default REVIEW_GATE=advisory: green CI and no
# protected path merge without waiting for (or obeying) the review
unset REVIEW_GATE
reset; w2; rm -f "$RD"/*; saved changes; go --owner claude7 --saved-review 12
t "#948 saved changes: merged anyway" '[ $rc = 0 ] && merged && grep -q "advisory (#948)" <<<"$out"'
reset; w2; rm -f "$RD"/*; go --owner claude7 --saved-review 12
t "#948 no saved review yet: merged" '[ $rc = 0 ] && merged'
reset; printf 'verdict: changes\nfile: /r/x\n' >"$T/review.out"; go 12
t "#948 own PR: no model review spent" '[ $rc = 0 ] && merged && ! reviewed'
reset; runs scan=failure; go 12
t "#948 red CI still blocks" '[ $rc = 1 ] && ! merged'
reset; echo '[[{"filename":"tools/hand-merge-pr"}]]' >"$T/files.json"; go 12
t "#948 protected path still blocks" '[ $rc = 1 ] && ! merged'
reset; rm -f "$RD"/*; sed -i "s#$ME/286-x#mgr/286-x#" "$T/pr.json"; go --manager-pr 12  # not claudeN/ (#1552)
t "#948 --manager-pr still needs the .ok" '[ $rc = 3 ] && ! merged'
export REVIEW_GATE=block

# #1781: two runs of one name in two check suites; only the newest counts
two() {  # two OLD NEW: lint at 08:10:13 (OLD), then 08:10:21 (NEW)
  local a="" b="" x j
  for x in "$1" "$2"; do
    case $x in
      pending) j='"status":"in_progress","conclusion":null' ;;
      *) j='"status":"completed","conclusion":"'"$x"'"' ;;
    esac
    [ -z "$a" ] && a=$j || b=$j
  done
  echo '[{"check_runs":[{"name":"lint","id":2,"started_at":"2026-12-21T08:10:21Z",'"$b"'},{"name":"lint","id":1,"started_at":"2026-12-21T08:10:13Z",'"$a"'}]}]' >"$T/runs.json"
}
reset; two failure success; go 12
t "#1781 old fail + newer success: merged" '[ $rc = 0 ] && merged'
reset; two success failure; go 12
t "#1781 old success + newer fail: red" '[ $rc = 1 ] && grep -q "lint=fail" <<<"$out" && ! merged'
reset; two failure pending; go 12
t "#1781 newer run in progress: pending" '[ $rc = 1 ] && grep -q "lint=pending" <<<"$out" && ! merged'
# manager #1583: newer run queued, no start time yet (both orders)
q='{"name":"lint","id":2,"started_at":null,"status":"queued","conclusion":null}'
o='{"name":"lint","id":1,"started_at":"2026-12-21T08:10:13Z","status":"completed","conclusion":"success"}'
reset; echo "[{\"check_runs\":[$o,$q]}]" >"$T/runs.json"; go 12
t "#1781 old ok + queued (old first): pending" '[ $rc = 1 ] && grep -q "lint=pending" <<<"$out" && ! merged'
reset; echo "[{\"check_runs\":[$q,$o]}]" >"$T/runs.json"; go 12
t "#1781 old ok + queued (queued first): pending" '[ $rc = 1 ] && grep -q "lint=pending" <<<"$out" && ! merged'

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
