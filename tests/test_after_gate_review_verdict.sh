#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #5063: the After: gate ignores a PR whose saved auto-review at its
# current head is needs-main-review (it moves only by hand). Any other
# verdict, no review file or an unreadable one keeps the hold.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/s" "$T/rev"
cat >"$T/bin/gh" <<XY
#!/bin/bash
echo "\$*" >>"$T/gh.log"
if [ "\$1 \$2" = "issue edit" ]; then exit 0; fi
if [ "\$1" = api ]; then cat "$T/s/body-\${2##*/}" 2>/dev/null || exit 1; exit 0; fi
if [ "\$1 \$2" = "pr list" ]; then cat "$T/s/prlist" 2>/dev/null || exit 1; exit 0; fi
if [ "\$1 \$2" = "issue list" ]; then cat "$T/s/list"; exit 0; fi
f="$T/s/\$1-\$3"; [ -f "\$f" ] || exit 1; cat "\$f"
XY
printf '#!/bin/sh\ncat "%s/cards.json"\n' "$T" >"$T/bin/cards"
printf '#!/bin/sh\necho "$*" >>"%s/say.log"\n' "$T" >"$T/bin/secretary"
printf '#!/bin/sh\necho "$*" >>"%s/board.log"\n' "$T" >"$T/bin/board"
chmod +x "$T/bin/"*
export BOARD_BIN=$T/bin/board UNBLOCK_AFTER_CACHE=$T/after.json REVIEW_DIR=$T/rev
export GH=$T/bin/gh SECRETARY=$T/bin/secretary CARDS_CMD=$T/bin/cards
export REPO=o/board PUBLIC_REPO=o/code BOARD_CONFIG=$T/none
HEAD=0123456789abcdef0123456789abcdef01234567
st() { echo "{\"state\":\"$3\"}" >"$T/s/$1-$2"; }
pr() { printf '{"number":%s,"title":"#5 x","files":[{"path":"tools/x"}],"body":"plain","updatedAt":"2027-01-01T00:00:00Z","headRefOid":"%s"}' "$1" "$2"; }
# review VERDICT [HEAD7]: saved review of PR 7 at $HEAD
review() { rm -f "$T"/rev/*; printf '[auto-review] %s (PR 7, head %s)\nbody\n' "$1" "${2:-0123456}" >"$T/rev/pr-7-${HEAD:0:12}-a.md"; }
setup() { rm -f "$T"/s/* "$T"/*.log "$T/after.json"
  printf '[{"number":9,"state":"OPEN","title":"dl: x","labels":["blocked"]}]' >"$T/cards.json"
  printf '[{"number":9,"comments":[{"body":"Blocked: After: PR 7"}]}]' >"$T/s/list"
  printf '[%s]' "$(pr 7 "${1:-$HEAD}")" >"$T/s/prlist"; st pr 7 OPEN; }
go() { "$D/tools/unblock-cards" >"$T/out.log" 2>&1; }
edits() { grep -c "issue edit 9 -R o/board --remove-label blocked" "$T/gh.log" 2>/dev/null || true; }

setup; review needs-main-review; go
t "R1 After: needs-main-review PR -> lifted" '[ "$(edits)" = 1 ] && grep -q "hand review" "$T/say.log"'
setup; review no-blocking-findings; go
t "R2 no-blocking-findings PR stays held" '[ "$(edits)" = 0 ]'
setup; review needs-main-review; printf 'garbage\n' >"$T/rev/pr-7-${HEAD:0:12}-a.md"; go
t "R3 unreadable review -> stays held" '[ "$(edits)" = 0 ]'
setup; rm -f "$T"/rev/*; go
t "R4 no review file -> stays held" '[ "$(edits)" = 0 ]'
setup fedcba9876543210fedcba9876543210fedcba98; review needs-main-review; go
t "R5 review of an OLD head -> stays held" '[ "$(edits)" = 0 ]'
# After: pass on a Queued card
rm -f "$T"/s/* "$T"/*.log "$T/after.json"
printf '[{"number":9,"state":"OPEN","status":"Queued","title":"dl: x","updated":"u1","labels":[]}]' >"$T/cards.json"
echo "After: PR 7" >"$T/s/body-9"; st pr 7 OPEN; printf '[%s]' "$(pr 7 $HEAD)" >"$T/s/prlist"
review needs-main-review; go
t "R6 After: pass does not block on it" '[ ! -s "$T/board.log" ]'
review no-blocking-findings; go
t "R7 After: pass blocks on a clean PR" '[ -s "$T/board.log" ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
