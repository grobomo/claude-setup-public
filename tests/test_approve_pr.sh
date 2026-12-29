#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/approve-pr (#606, #714) with a fake gh and a fake
# secretary. #714: REPO (the board's card repo, from board.env) must
# never pick the PR repo; PR_REPO, then PUBLIC_REPO do.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
H=0123456789abcdef0123456789abcdef01234567
mkdir -p "$T/bin"
cat >"$T/bin/gh" <<G
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$*" in
  "api "*) cat "$T/files.json" ;;
  *"pr review "*) exit \${REVIEW_RC:-0} ;;
  *"-R x/pub "*|*"-R x/env "*|*"-R o/p "*)
    echo '{"state":"OPEN","headRefOid":"$H","title":"'"\${TITLE-#1 x}"'","body":"'"\${BODY-B}"'"}' ;;
  *) echo "GraphQL: Could not resolve to a PullRequest" >&2; exit 1 ;;
esac
G
cat >"$T/bin/sec" <<G
#!/bin/bash
echo "\$*" >>"$T/sec.log"
G
chmod +x "$T/bin/"*
echo '[[{"filename":"README.md"}]]' >"$T/files.json"
printf 'REPO=o/cards\nPUBLIC_REPO=x/pub\n' >"$T/board.env"
export PATH=$T/bin:$PATH SECRETARY=$T/bin/sec REVIEW_DIR=$T/rv
export BOARD_CONFIG=$T/board.env
unset PR_REPO PUBLIC_REPO
AP=$D/tools/approve-pr
go() { rm -f "$T/gh.log" "$T/sec.log" "$T/rv/"*; out=$(python3 -I "$AP" "$@" 2>&1); rc=$?; }

# the 2026-12-15 case: set -a; . board.env exported REPO=o/cards
REPO=other/board go 479
t "REPO ignored: gh got -R x/pub" '[ $rc = 0 ] && grep -q "^pr view 479 -R x/pub " "$T/gh.log"'
t "REPO ignored: never -R other/board" '! grep -q "other/board" "$T/gh.log"'
t "approval file written" '[ -f "$T/rv/pr-479-${H:0:12}.ok" ]'
t "trail on the PR repo" 'grep -q "^say x/pub#479 " "$T/sec.log"'

REPO=other/board PUBLIC_REPO=x/env go 479
t "env PUBLIC_REPO beats board.env" 'grep -q -- "-R x/env " "$T/gh.log"'
PR_REPO=o/p PUBLIC_REPO=x/env go 479
t "PR_REPO beats PUBLIC_REPO" 'grep -q -- "-R o/p " "$T/gh.log"'

PR_REPO=no/such go 479
t "not found: exit 1, names repo" '[ $rc = 1 ] && grep -q "PR 479 in no/such: GraphQL: Could not resolve" <<<"$out"'
t "not found: no file" '[ -z "$(ls -A "$T/rv" 2>/dev/null)" ]'

BOARD_CONFIG=/nonexistent REPO=o/cards go 479
t "only REPO set: no repo, exit 1" '[ $rc = 1 ] && grep -q "no repo" <<<"$out" && [ ! -e "$T/gh.log" ]'

# #907: never OK over a changes review
mkdir -p "$T/rv"
R=$T/rv/pr-479-${H:0:12}
TAG=$(printf B | sha256sum | cut -c1-8)
rv() { printf '[auto-review] %s (PR 479)\n\nFixes:\n1. fix the thing\n' "$1" >"$2"; }
pre() { rm -rf "$T/rv"; mkdir -p "$T/rv"; rm -f "$T/gh.log" "$T/sec.log"; }
go2() { out=$(python3 -I "$AP" "$@" 2>&1); rc=$?; }
pre; rv changes "$R-$TAG.md"; go2 479
t "changes review: exit 5" '[ $rc = 5 ] && grep -q "fix the thing" <<<"$out" && grep -q "$TAG.md" <<<"$out"'
t "changes review: no .ok, no comment" '[ ! -e "$R.ok" ] && [ ! -e "$T/sec.log" ]'
pre; rv no-blocking-findings "$R-$TAG.md"; go2 479
t "ok review: approved" '[ $rc = 0 ] && [ -f "$R.ok" ]'
pre; go2 479
t "no review: approved" '[ $rc = 0 ] && [ -f "$R.ok" ]'
pre; rv changes "$R-$TAG.md"; BODY=B2 go2 479
t "#3840 body changed since changes review: not blocked" '[ $rc = 0 ] && [ -f "$R.ok" ]'
pre; rv changes "$R-$TAG.md"; BODY=B go2 479
t "#3840 same body: still blocked" '[ $rc = 5 ]'
pre; rv changes "$R-$TAG.md"; go2 479 --over-changes "nit only"
t "over-changes: approved, reason in trail" '[ $rc = 0 ] && [ -f "$R.ok" ] && grep -q "Manager: OK over auto-review changes: nit only" "$T/sec.log"'
pre; rv changes "$R-$TAG.md"; go2 479 --over-changes ""
t "over-changes empty: usage, exit 4" '[ $rc = 4 ] && [ ! -e "$R.ok" ]'
go2 479 --over-changes
t "over-changes no reason: exit 4" '[ $rc = 4 ]'
pre; rv changes "/$T/rv/pr-479-ffffffffffff-$TAG.md"; go2 479
t "other head's changes review ignored" '[ $rc = 0 ]'

# #1577: protected PR gets the "Manager: OK" review
P='[[{"filename":"README.md"},{"filename":"modules/claude/gsu-run/x"}]]'
pre; echo "$P" >"$T/files.json"; go2 479 "tested ok"
t "protected: review with head12 + reason" '[ $rc = 0 ] && grep -q "^pr review 479 -R x/pub --comment -b Manager: OK on ${H:0:12}. tested ok$" "$T/gh.log" && grep -q "review posted" <<<"$out"'
pre; echo '[[{"filename":"x","previous_filename":"modules/claude/gsu-run/x"}]]' >"$T/files.json"; go2 479
t "protected by rename source: review" 'grep -q "^pr review 479" "$T/gh.log"'
pre; echo '[[{"filename":"README.md"}]]' >"$T/files.json"; go2 479
t "unprotected: no review, says so" '[ $rc = 0 ] && ! grep -q "^pr review" "$T/gh.log" && grep -q "not protected" <<<"$out"'
pre; echo "$P" >"$T/files.json"; rv changes "$R-$TAG.md"; go2 479
t "changes: refused, no review" '[ $rc = 5 ] && ! grep -q "^pr review" "$T/gh.log"'
pre; echo "$P" >"$T/files.json"; REVIEW_RC=1 go2 479
t "review post fails: exit 6" '[ $rc = 6 ]'
pre; echo 'junk' >"$T/files.json"; go2 479
t "files unreadable: fail closed exit 6, no review" '[ $rc = 6 ] && ! grep -q "^pr review" "$T/gh.log"'
echo '[[{"filename":"README.md"}]]' >"$T/files.json"

# #1591: exit codes of check-protected-paths (stub): 4 = tier P, not a failure
printf '#!/bin/bash\ncat >/dev/null\necho "S: modules/x"\nexit "${STUB_RC:-0}"\n' >"$T/bin/cpp"
chmod +x "$T/bin/cpp"
echo "$P" >"$T/files.json"
pre; STUB_RC=0 CHECK_PROTECTED=$T/bin/cpp go2 479
t "stub exit 0: not protected, no review" '[ $rc = 0 ] && ! grep -q "^pr review" "$T/gh.log" && grep -q "not protected" <<<"$out"'
pre; STUB_RC=1 CHECK_PROTECTED=$T/bin/cpp go2 479 "why"
t "stub exit 1: review posted" '[ $rc = 0 ] && grep -q "^pr review 479" "$T/gh.log" && grep -q "review posted" <<<"$out"'
pre; STUB_RC=4 CHECK_PROTECTED=$T/bin/cpp go2 479
t "stub exit 4: tier P, exit 0, no review, approved" '[ $rc = 0 ] && ! grep -q "^pr review" "$T/gh.log" && grep -q "tier P" <<<"$out" && [ -f "$R.ok" ]'
pre; STUB_RC=2 CHECK_PROTECTED=$T/bin/cpp go2 479
t "stub exit 2: fail closed exit 6, no review" '[ $rc = 6 ] && ! grep -q "^pr review" "$T/gh.log" && grep -q "check failed" <<<"$out"'
echo '[[{"filename":"README.md"}]]' >"$T/files.json"

# #1751: REASON keeps line breaks; a gate refusal leaves no .ok
pre; echo "$P" >"$T/files.json"; CLAIM_GATE_HOOK=/nonexistent go2 479 "$(printf 'tests passed\nEvidence: tools/approve-pr:1')"
t "two-line reason: Evidence starts a line" '[ $rc = 0 ] && grep -q "^Evidence: tools/approve-pr:1$" "$T/gh.log" && [ -f "$R.ok" ]'
pre; echo "$P" >"$T/files.json"; go2 479 "all tests passed"
t "gate refuses: exit 2, no .ok, no review" '[ $rc = 2 ] && [ ! -e "$R.ok" ] && ! grep -q "^pr review" "$T/gh.log" 2>/dev/null && grep -q "evidence gate" <<<"$out"'
# #1853: the header is not judged; only the REASON is
printf '#!/bin/sh\ngrep -q "Manager: OK" "$1" && { echo "no evidence entry: header"; exit 1; }\ngrep -q "bogus" "$1" && { echo "refused bogus"; exit 1; }\nexit 0\n' >"$T/hook"; chmod +x "$T/hook"
pre; echo "$P" >"$T/files.json"; CLAIM_GATE_HOOK="$T/hook" go2 479 "$(printf 'tests passed\nEvidence: tools/approve-pr:1')"
t "header not judged: good reason passes, .ok written" '[ $rc = 0 ] && [ -f "$R.ok" ] && grep -q "^pr review 479" "$T/gh.log"'
pre; echo "$P" >"$T/files.json"; CLAIM_GATE_HOOK="$T/hook" go2 479 "$(printf 'bogus tests passed\nEvidence: tools/approve-pr:1')"
t "header not judged: bad reason still refused" '[ $rc = 2 ] && [ ! -e "$R.ok" ] && ! grep -q "^pr review" "$T/gh.log" 2>/dev/null'
echo '[[{"filename":"README.md"}]]' >"$T/files.json"

# #3884: an empty or blank REASON is refused, not a silent no-reason OK
pre; echo "$P" >"$T/files.json"; go2 479 ""
t "empty reason: exit 4, says so, nothing posted, no .ok" '[ $rc = 4 ] && grep -q "^empty reason" <<<"$out" && [ ! -e "$R.ok" ] && [ ! -e "$T/gh.log" ] && [ ! -e "$T/sec.log" ]'
pre; echo "$P" >"$T/files.json"; go2 479 "   "
t "three-space reason: exit 4, nothing posted, no .ok" '[ $rc = 4 ] && grep -q "^empty reason" <<<"$out" && [ ! -e "$R.ok" ] && [ ! -e "$T/gh.log" ] && [ ! -e "$T/sec.log" ]'
pre; echo "$P" >"$T/files.json"; go2 479
t "no reason argument: still approved" '[ $rc = 0 ] && [ -f "$R.ok" ]'
pre; echo "$P" >"$T/files.json"; CLAIM_GATE_HOOK="$T/hook" go2 479 "$(printf 'bogus tests passed\nEvidence: tools/approve-pr:1')"
t "real reason: still judged by the claim gate" '[ $rc = 2 ] && [ ! -e "$R.ok" ]'
echo '[[{"filename":"README.md"}]]' >"$T/files.json"

# #2082: an over-long REASON is refused, never cut before the gate
mkdir -p "$T/st/kept-output"; K=$T/st/kept-output/202612-run.txt; echo out >"$K"
mk() { local ev="Evidence: $K" n=$(( $1 - ${#K} - 11 )); printf '%*s\n%s' "$n" "" "$ev" | sed '1s/ /x/g'; }
pre; echo "$P" >"$T/files.json"; STATE_DIR=$T/st CLAIM_GATE_HOOK=/nonexistent go2 479 "$(mk 1001)"
t "1001-char reason: refused with length, no .ok" '[ $rc = 2 ] && grep -q "reason is 1001 chars, max 1000: shorten it" <<<"$out" && [ ! -e "$R.ok" ] && ! grep -q "saved output file missing" <<<"$out"'
pre; echo "$P" >"$T/files.json"; STATE_DIR=$T/st CLAIM_GATE_HOOK=/nonexistent go2 479 "$(mk 1000)"
t "1000-char reason with kept file: passes" '[ $rc = 0 ] && [ -f "$R.ok" ]'
echo '[[{"filename":"README.md"}]]' >"$T/files.json"


# #3702: a title with no card number is refused
pre; TITLE='Fix the sweep' go2 7
t "no card in title: exit 2, message" '[ $rc = 2 ] && grep -q "^PR 7: title has no card number; add (part of #CARD) and run approve-pr again$" <<<"$out"'
t "no card in title: no .ok, no comment" '[ -z "$(ls -A "$T/rv")" ] && [ ! -e "$T/sec.log" ]'
pre; TITLE='#12 x' go2 7
t "title #12 x: approved" '[ $rc = 0 ] && [ -f "$T/rv/pr-7-${H:0:12}.ok" ]'
pre; TITLE='x (part of #12)' go2 7
t "title part of #12: approved" '[ $rc = 0 ] && [ -f "$T/rv/pr-7-${H:0:12}.ok" ]'

echo "== --head (#3981)"
pre; go2 7 --head "${H:0:12}"
t "--head matches: approved" '[ $rc = 0 ] && [ -f "$T/rv/pr-7-${H:0:12}.ok" ]'
pre; go2 7 --head deadbeef
t "--head moved: exit 7" '[ $rc = 7 ]'
t "--head moved: message" 'echo "$out" | grep -q "head moved: reviewed deadbeef, now ${H:0:12}"'
t "--head moved: no .ok, no comment" '[ -z "$(ls -A "$T/rv")" ] && [ ! -e "$T/sec.log" ]'
pre; go2 7 --head zz
t "--head not hex: exit 4" '[ $rc = 4 ]'
pre; go2 7
t "no --head: approved" '[ $rc = 0 ] && [ -f "$T/rv/pr-7-${H:0:12}.ok" ]'
t "no --head: first line names head" '[ "$(echo "$out" | head -1)" = "approving head ${H:0:12} (no --head given)" ]'

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
