#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2012  # eval strings; names are fixed
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4030: tools/review-worker-pr carries the open findings of earlier
# reviews of the same PR head. Fake gh, grade and claude, in the stub
# style of tests/test_review_worker_pr.sh. Fixtures: the two reviews
# of PR 3616 head 9d0a413 (02:19 "deploy the remotes before merging",
# 02:33 no-blocking-findings), renamed to PR 12 and a test head.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RV=${RV:-$D/tools/review-worker-pr}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }
mkdir -p "$T/bin"
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
export BOARD_CONFIG=$T/board.env
export REVIEW_DIR=$T/out ROUTE_OWNER=owner
export REFUSALS_LOG=$T/refusals.jsonl ROUTE_OUT=$T/routes
export CLAUDE_BIN=$T/bin/claude GRADE_CMD=$T/bin/grade
export EVIDENCE_CMD=/bin/true
unset REPO AUTO_APPROVE; export PROTECTED_REVIEW=0
H=0123456789abcdef0123456789abcdef01234567
H2=fedcba9876543210fedcba9876543210fedcba98

cat >"$T/bin/gh" <<EOF
#!/bin/bash
case "\$1 \$2" in
  "pr view") cat "$T/pr.json" ;;
  "pr diff") printf 'diff --git a/x b/x\n+line\n' ;;
  "issue view") echo '{"title":"Card","body":"Body","comments":[]}' ;;
  "api user") echo owner ;;
  *) exit 1 ;;
esac
EOF
cat >"$T/bin/grade" <<'EOF'
#!/bin/bash
echo "grade 7/7: tests ok"
EOF
cat >"$T/bin/claude" <<EOF
#!/bin/bash
printf '%s\n' "\$@" >"$T/claude.args"
cat >"$T/claude.stdin"
echo x >>"$T/claude.calls"
if [ -e "$T/claude.out2" ] && [ "\$(wc -l <"$T/claude.calls")" -ge 2 ]; then cat "$T/claude.out2"; exit 0; fi
cat "$T/claude.out"
EOF
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH

# prj HEAD: the PR as gh pr view prints it
prj() {
  printf '{"number":12,"title":"#133 x","body":"design","headRefName":"claude2/133-x","headRefOid":"%s","state":"OPEN","files":[{"path":"tools/a"}],"comments":[]}\n' "$1" >"$T/pr.json"
}
# raw JSON: structured_output given as is
raw() { printf '{"is_error":false,"structured_output":%s}\n' "$1" >"$T/claude.out"; }
# saved NAME VERDICT FIX...: an earlier review file, one hour old
saved() {
  local f=$T/out/$1 v=$2 i=1; shift 2
  { echo "[auto-review] $v (PR 12, head ${H:0:7})"; echo
    echo "Machine checks (grade-worker-pr):"; echo "    grade 7/7"
    if [ $# -gt 0 ]; then echo; echo "Fixes:"; fi
    for x in "$@"; do echo "$i. $x"; i=$((i+1)); done; } >"$f"
  touch -d '-1 hour' "$f"
}
DEP="Deploy the remotes before merging: route-start needs the new helper on every remote."
reset() {
  rm -rf "$T/out" "$T/claude.calls" "$T/claude.out2" "$T/claude.stdin"
  mkdir -p "$T/out"; prj "$H"
  # 02:19: changes, fix 3 is the deploy step; 02:33: no findings
  saved "pr-12-${H:0:12}-aaaaaaaa.md" changes "Nit: shorter name." "Add a test." "$DEP"
  saved "pr-12-${H:0:12}-bbbbbbbb.md" no-blocking-findings
  touch -d '-30 min' "$T/out/pr-12-${H:0:12}-bbbbbbbb.md"
}
run() { "$RV" 12 >"$T/o" 2>"$T/e"; echo $? >"$T/rc"; }
rc() { [ "$(cat "$T/rc")" = "$1" ]; }
OK=$T/out/pr-12-${H:0:12}.ok
NEW() { ls -t "$T"/out/pr-12-*-*.md | head -1; }

# ---- the PR 3616 case: second look of the same head says no findings ----
reset; raw '{"verdict":"no-blocking-findings","fixes":[],"earlier":[]}'; run
t "E1 rc 0" 'rc 0'
t "E1 forced to changes" 'grep -qx "verdict: changes" "$T/o"'
t "E1 no .ok while an earlier finding is open" '[ ! -e "$OK" ]'
t "E1 both findings carried into the fixes" 'grep -qx "1. Still open from an earlier review (E1): Add a test." "$(NEW)" && grep -qxF "2. Still open from an earlier review (E2): $DEP" "$(NEW)"'
t "E1 prompt lists the earlier findings" 'grep -qx "E1. Add a test." "$T/claude.stdin" && grep -qxF "E2. $DEP" "$T/claude.stdin"'
t "E1 Nit left out" '! grep -q "Nit: shorter name" "$T/claude.stdin"'
t "E1 open lines rendered" 'grep -qx "Earlier findings still open:" "$(NEW)"'

# only the deploy finding, so ids are fixed for the rest
reset; saved "pr-12-${H:0:12}-aaaaaaaa.md" changes "$DEP"
raw '{"verdict":"no-blocking-findings","fixes":[],"earlier":[{"finding":"E1","status":"open","evidence":"no deploy step in the PR"}]}'; run
t "E2 marked open: changes, no .ok" 'grep -qx "verdict: changes" "$T/o" && [ ! -e "$OK" ]'
t "E2 open evidence rendered" 'grep -qx "    E1 open: no deploy step in the PR" "$(NEW)"'

reset; saved "pr-12-${H:0:12}-aaaaaaaa.md" changes "$DEP"
raw '{"verdict":"no-blocking-findings","fixes":[],"earlier":[{"finding":"E1","status":"resolved","evidence":"PR body: deploy-main ran on both remotes"}]}'; run
t "E3 resolved with evidence: .ok written" 'rc 0 && grep -qx "verdict: no-blocking-findings" "$T/o" && [ -e "$OK" ]'
t "E3 resolved line rendered" 'grep -q "^    E1 resolved: Deploy the remotes.* -- PR body: deploy-main ran on both remotes$" "$(NEW)"'

reset; saved "pr-12-${H:0:12}-aaaaaaaa.md" changes "$DEP"
raw '{"verdict":"no-blocking-findings","fixes":[],"earlier":[{"finding":"E1","status":"resolved","evidence":"  "}]}'; run
t "E4 resolved without evidence counts as open" 'grep -qx "verdict: changes" "$T/o" && [ ! -e "$OK" ]'

reset; saved "pr-12-${H:0:12}-aaaaaaaa.md" changes "$DEP"
raw '{"verdict":"no-blocking-findings","fixes":[],"earlier":[{"finding":"E9","status":"resolved","evidence":"x"}]}'; run
t "E5 a wrong id does not resolve E1" 'grep -qx "verdict: changes" "$T/o" && [ ! -e "$OK" ]'

# ---- a different head ignores the earlier review ----
reset; prj "$H2"; raw '{"verdict":"no-blocking-findings","fixes":[],"earlier":[]}'; run
t "E6 new head: .ok, no earlier list" '[ -e "$T/out/pr-12-${H2:0:12}.ok" ] && ! grep -q "Earlier reviews" "$T/claude.stdin"'

# ---- check() refuses a bad status ----
reset; raw '{"verdict":"no-blocking-findings","fixes":[],"earlier":[{"finding":"E1","status":"done","evidence":"x"}]}'; run
t "E7 unknown status refused (rc 3, .refused)" 'rc 3 && ls "$T"/out/*.refused >/dev/null 2>&1 && [ ! -e "$OK" ]'
reset; raw '{"verdict":"no-blocking-findings","fixes":[],"earlier":[{"finding":"E1","evidence":"x"}]}'; run
t "E8 missing status refused" 'rc 3 && grep -q "status missing" "$T/e"'
reset; raw '{"verdict":"no-blocking-findings","fixes":[],"earlier":[{"finding":"E1","status":"resolved","evidence":"see https://evil.example/x"}]}'; run
t "E9 evidence URL redacted after the re-ask (#4785)" 'rc 0 && ! grep -rq evil.example "$T"/out/*.md'

# ---- TOO_LONG retry keeps working with earlier findings ----
reset; saved "pr-12-${H:0:12}-aaaaaaaa.md" changes "$DEP"
raw '{"verdict":"changes","fixes":[5],"earlier":[]}'
printf '{"is_error":false,"structured_output":{"verdict":"no-blocking-findings","fixes":[],"earlier":[{"finding":"E1","status":"resolved","evidence":"diff adds deploy step"}]}}\n' >"$T/claude.out2"; run
t "E10 retry then resolved: .ok" 'rc 0 && [ "$(wc -l <"$T/claude.calls")" = 2 ] && [ -e "$OK" ]'

# ---- a third review: the carried fix is not counted twice ----
reset; saved "pr-12-${H:0:12}-aaaaaaaa.md" changes "$DEP"
raw '{"verdict":"no-blocking-findings","fixes":[],"earlier":[]}'; run
sed -i 's/"body":"design"/"body":"design 2"/' "$T/pr.json"; run
t "E11 third look: one earlier finding, still open" 'grep -qF "E1. $DEP" "$T/claude.stdin" && ! grep -q "^E2\. " "$T/claude.stdin" && [ ! -e "$OK" ]'

# ---- needs-main-review files carry nothing; no earlier = old path ----
reset; rm -f "$T"/out/*; printf '[auto-review] needs-main-review (PR 12, head x)\n\nFixes:\n1. The main Claude reviews it.\n' >"$T/out/pr-12-${H:0:12}-cccccccc.md"
raw '{"verdict":"no-blocking-findings","fixes":[]}'; run
t "E12 needs-main-review ignored, old output (no earlier key) ok" 'rc 0 && [ -e "$OK" ] && ! grep -q "Earlier reviews" "$T/claude.stdin"'

# ---- same body re-run: the file it overwrites still counts ----
reset; rm -f "$T"/out/*; raw '{"verdict":"changes","fixes":["'"$DEP"'"],"earlier":[]}'; run
raw '{"verdict":"no-blocking-findings","fixes":[],"earlier":[]}'; run
t "E13 re-run of the same body keeps the finding" 'grep -qx "verdict: changes" "$T/o" && [ ! -e "$OK" ]'

t "E14 schema asks for earlier with a status enum" 'grep -A1 -x -- --json-schema "$T/claude.args" | grep -q "\"earlier\".*\"enum\": \[\"resolved\", \"open\"\]"'
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
