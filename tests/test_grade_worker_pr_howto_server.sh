#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #5007: grade-worker-pr --preflight refuses a How to test step that
# asks the user to check the server (files, logs, commands; #4137).
D=$(cd "$(dirname "$0")/.." && pwd)
G=${1:-$D/tools/grade-worker-pr}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
q() { git -C "$T/r" "$@" >/dev/null 2>&1; }
git init -q -b main "$T/r"
q config user.email t@example.com; q config user.name t
echo a > "$T/r/a"; q add a; q commit -m base
q checkout -b w; echo b > "$T/r/b.md"; q add .; q commit -m w
B="$T/body"
pf() { out=$(cd "$T/r" && GRADE_TITLE="#9 X" "$G" --preflight "$B" main 2>&1); rc=$?; }
H='## Plan\nDo it. See #1.\nLesson: none because test.\n'
printf "$H## How to test\n1. Run check-wiki-links on the server.\nTap ok if it works, problem if not.\n" >"$B"
pf
[ "$rc" = 1 ] && echo "$out" | grep -q '^howto:' && ok "server step refused" || no "refused ($rc $out)"
printf "$H## How to test\n1. Read wiki/x.md on the box.\n" >"$B"
pf
echo "$out" | grep -q '^howto:' && ok "path step refused" || no "path ($out)"
printf "$H## How to test\n1. Open the app, tap the card.\n2. See the new line.\nTap ok if it works, problem if not.\n" >"$B"
pf
echo "$out" | grep -q '^howto:' && no "phone steps refused ($out)" || ok "phone steps pass"
printf "$H## Notes\nRun tools/x.\n" >"$B"
pf
echo "$out" | grep -q '^howto:' && no "outside section refused" || ok "other sections not scanned"
exit $fail
