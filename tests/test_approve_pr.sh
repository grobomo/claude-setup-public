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
  *"-R x/pub "*|*"-R x/env "*|*"-R o/p "*)
    echo '{"state":"OPEN","headRefOid":"$H"}' ;;
  *) echo "GraphQL: Could not resolve to a PullRequest" >&2; exit 1 ;;
esac
G
cat >"$T/bin/sec" <<G
#!/bin/bash
echo "\$*" >>"$T/sec.log"
G
chmod +x "$T/bin/"*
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

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
