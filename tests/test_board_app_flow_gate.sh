#!/bin/bash
# #3854, #3893: board verify refuses an app-screen card (label, or PR in comms-app) whose steps hold a grep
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
case "$*" in "issue view"*) cat "$CARD";; "pr list"*) cat "$PRS";; esac
G
printf '#!/bin/sh\ncat "$4" >>"%s/say.log"\n' "$T" >"$T/bin/secretary"
chmod +x "$T/bin/"*
export GH=$T/bin/gh SECRETARY=$T/bin/secretary BOARD_SNAPSHOT=$T/snap GHLOG=$T/gh.log CARD=$T/card.json PRS=$T/prs.json
echo "[]" >"$T/prs.json"
printf "REPO=o/board\nPUBLIC_REPO=o/code\n" >"$T/board.env"
export BOARD_CONFIG=$T/board.env
BOARD=${BOARD:-$D/tools/board}
go() { rm -f "$T/say.log"; OUT=$("$BOARD" verify 5 --test-text "$1" 2>&1); RC=$?; }
G1='How to test:\n1. grep -q Summarize tools/x'
G1=$(printf "$G1")
R1='How to test: tools/run-app-flow passed 4 steps'
UI='[{"title":"#5 Fix button","files":[{"path":"modules/comms-app/a.js"}]}]'
echo '{"labels":[]}' >"$T/card.json"; echo "$UI" >"$T/prs.json"
go "$G1"; t "PR changes comms-app + grep only -> refused rc 2" '[ $RC = 2 ] && [[ $OUT == *run-app-flow* ]] && [ ! -e "$T/say.log" ]'
go "$R1 grep -q a b"; t "grep plus run-app-flow result -> not refused" '[[ $OUT != *"not a UX test"* ]]'
echo '{"labels":[{"name":"app-screen"}]}' >"$T/card.json"; echo "[]" >"$T/prs.json"
go "$G1"; t "label app-screen -> refused" '[ $RC = 2 ]'
echo '{"labels":[]}' >"$T/card.json"
go "$G1"; t "other card with grep -> not refused" '[[ $OUT != *"not a UX test"* ]]'
echo '{"title":"App-screen gate","body":"app screen grep","labels":[]}' >"$T/card.json"
echo '[{"title":"#5 gate","files":[{"path":"tools/board"}]}]' >"$T/prs.json"
go "$G1"; t "#3854-like (words, PR only tools/) -> not refused" '[[ $OUT != *"not a UX test"* ]]'
echo "$UI" >"$T/prs.json"; echo '{"labels":[]}' >"$T/card.json"
go "Checked the grep result by eye, no run"; t "prose naming grep -> not refused" '[[ $OUT != *"not a UX test"* ]]'
go 'Run `grep -q X f` and look'; t "backtick grep -> refused" '[ $RC = 2 ]'
echo '[{"title":"#55 other","files":[{"path":"modules/comms-app/a.js"}]}]' >"$T/prs.json"
go "$G1"; t "other card's PR (#55) -> not refused" '[[ $OUT != *"not a UX test"* ]]'
exit $fail
