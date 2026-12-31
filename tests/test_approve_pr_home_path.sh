#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #4483: approve-pr posts ~ for the home dir in the public review,
# while the evidence gate still reads the absolute path; the
# public_text check refuses a body with the home dir; the fixer
# rewrites past review bodies. Offline: fake gh, fake secretary.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap '[ -n "${KEEP:-}" ] || rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
H=0123456789abcdef0123456789abcdef01234567
mkdir -p "$T/bin" "$T/h/.local/state/claude-setup/kept-output"
cat >"$T/bin/gh" <<G
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$*" in
  "api -X PUT "*) exit 0 ;;
  "api --paginate --slurp repos/x/pub/pulls/7/reviews") cat "$T/rev.json" ;;
  "api --paginate --slurp "*/reviews) echo "HTTP 404: Not Found" >&2; exit 1 ;;
  "api "*) echo '[[{"filename":"modules/claude/gsu-run/x"}]]' ;;
  *"pr review "*) exit 0 ;;
  *) echo '{"state":"OPEN","headRefOid":"$H","title":"#1 x","body":"B"}' ;;
esac
G
printf '#!/bin/sh\ncp "$1" "%s/gate.txt"\nexit 0\n' "$T" >"$T/hook"
printf '#!/bin/sh\nexit 0\n' >"$T/bin/sec"
chmod +x "$T/bin/"* "$T/hook"
K=$T/h/.local/state/claude-setup/kept-output/202612-run.txt
echo out >"$K"
export PATH=$T/bin:$PATH SECRETARY=$T/bin/sec REVIEW_DIR=$T/rv
unset STATE_DIR
export PR_REPO=x/pub HOME=$T/h CLAIM_GATE_HOOK=$T/hook
out=$(python3 -I "$D/tools/approve-pr" 479 "$(printf 'tests passed\nEvidence: %s' "$K")" 2>&1); rc=$?
t "approved, review posted" '[ $rc = 0 ] && grep -q "review posted" <<<"$out"'
t "gate read the absolute path" 'grep -qF "Evidence: $K" "$T/gate.txt"'
t "review posts ~/.local/state/claude-setup/kept-output/202612-run.txt" 'grep -qF "Evidence: ~/.local/state/claude-setup/kept-output/202612-run.txt" "$T/gh.log"'
t "review never holds the home dir" '! grep "pr review" "$T/gh.log" | grep -qF "$T/h"'

PT() { python3 -I -c "import sys; sys.path.insert(0, '$D/tools'); import public_text as p; $1"; }
t "check refuses a body with the home dir" '[ "$(PT "print(p.holds_home(\"see $T/h/x\"))")" = True ]'
t "check passes the ~ form" '[ "$(PT "print(p.holds_home(\"see ~/x\"))")" = False ]'
t "a longer user name is not this home" '[ "$(PT "print(p.tilde(\"$T/h2/x\"))")" = "$T/h2/x" ]'

# the fixer: --home for the user that posted; only matching bodies
rm -f "$T/gh.log"
printf '[[{"id":11,"body":"ok at /home/mgr/a.txt"},{"id":12,"body":"clean"}]]' >"$T/rev.json"
# shellcheck disable=SC2034  # read in the eval strings
out=$(GH=$T/bin/gh python3 -I "$D/tools/fix-home-paths-in-pr-reviews" --home /home/mgr 6 7 2>&1)
# shellcheck disable=SC2034
rc=$?
t "fixer: edits review 11 to ~" '[ $rc = 0 ] && grep -qF "api -X PUT -f body=ok at ~/a.txt repos/x/pub/pulls/7/reviews/11" "$T/gh.log"'
t "fixer: leaves a clean review alone" '! grep -q "reviews/12" "$T/gh.log" && grep -q "^1 reviews fixed" <<<"$out"'
rm -f "$T/gh.log"
# shellcheck disable=SC2034  # read in the eval strings
out=$(GH=$T/bin/gh python3 -I "$D/tools/fix-home-paths-in-pr-reviews" --dry-run --home /home/mgr 7 2>&1)
t "fixer --dry-run edits nothing" '! grep -q PUT "$T/gh.log" && grep -q "would fix PR 7 review 11" <<<"$out"'

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
