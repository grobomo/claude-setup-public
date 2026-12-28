#!/bin/bash
# #3854: board verify refuses an app-screen card whose steps hold a grep
# shellcheck disable=SC2034,SC2016  # OUT RC are read in eval strings
# and no run-app-flow result. Fake gh and secretary.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
mkdir "$T/bin"
cat >"$T/bin/gh" <<'G'
#!/bin/sh
echo "$*" >>"$GHLOG"
case "$*" in "issue view"*) cat "$CARD";; esac
G
printf '#!/bin/sh\ncat "$4" >>"%s/say.log"\n' "$T" >"$T/bin/secretary"
chmod +x "$T/bin/"*
export GH=$T/bin/gh SECRETARY=$T/bin/secretary BOARD_SNAPSHOT=$T/snap GHLOG=$T/gh.log CARD=$T/card.json
printf "REPO=o/board\nPUBLIC_REPO=o/code\n" >"$T/board.env"
export BOARD_CONFIG=$T/board.env
BOARD=${BOARD:-$D/tools/board}
go() { rm -f "$T/say.log"; OUT=$("$BOARD" verify 5 --test-text "$1" 2>&1); RC=$?; }
G1='How to test: grep -q Summarize tools/x'
R1='How to test: tools/run-app-flow passed 4 steps'
echo '{"title":"Case screen","body":"fix the app screen","labels":[]}' >"$T/card.json"
go "$G1"; t "app-screen + grep only -> refused rc 2" '[ $RC = 2 ] && [[ $OUT == *run-app-flow* ]] && [ ! -e "$T/say.log" ]'
go "$R1 grep -q a b"; t "grep plus run-app-flow result -> not refused" '[[ $OUT != *"not a UX test"* ]]'
echo '{"title":"T","body":"x","labels":[{"name":"app-screen"}]}' >"$T/card.json"
go "$G1"; t "label app-screen -> refused" '[ $RC = 2 ]'
echo '{"title":"Router","body":"x","labels":[]}' >"$T/card.json"
go "$G1"; t "other card with grep -> not refused" '[[ $OUT != *"not a UX test"* ]]'
exit $fail
