#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4338: tools/check-added-pin-words reads a fixture diff on stdin.
D=$(cd "$(dirname "$0")/.." && pwd)
C=${CHECK:-$D/tools/check-added-pin-words}
fail=0
d() { printf 'diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n@@ -0,0 +1 @@\n+%s\n' "$1" "$1" "$1" "$1" "$2"; }
t() { # name want file line
  d "$3" "$4" | bash "$C" --stdin >/dev/null 2>&1; got=$?
  if [ "$got" = "$2" ]; then echo "ok $1"; else echo "FAIL $1 (exit $got, want $2)"; fail=1; fi
}
t "PIN_ name fails" 1 tools/x 'PIN_TOPICS=1'
t "_PIN name fails" 1 tools/x 'TOPIC_PIN=1'
t "pinned card fails" 1 tools/x '# the pinned card'
t "pin label fails" 1 tools/x 'add the pin label'
t "sha256 pin passes" 0 tools/x 'FOO_SHA256_PIN=abc  # sha256 pin'
t "retired-ok passes" 0 tools/x 'PIN_TOPICS=1  # retired-ok'
t "app card pin passes" 0 tools/x 'POST api/pin the card'
t "history file passes" 0 wiki/lessons/1-x.md 'the pinned card'
t "clean line passes" 0 tools/x 'assign the card'
d tools/post-pinned-progress '#!/bin/bash' | bash "$C" --stdin >/dev/null 2>&1
[ $? = 1 ] && echo "ok -pinned- file name fails" || { echo "FAIL file name"; fail=1; }
t "== no longer passes PIN_" 1 tools/x '[ "$PIN_X" == 1 ]'
R=$(mktemp -d); trap 'rm -rf "$R"' EXIT
( cd "$R" && git init -q && git config user.email a@b && git config user.name n &&
  echo a > a && git add a && git commit -qm one &&
  echo 'PIN_TOPICS=1' > b && git add b && git commit -qm two &&
  BASE=nonexistent bash "$C" >"$R/out" 2>"$R/err"; echo $? >"$R/rc" )
if [ "$(cat "$R/rc")" = 1 ] && grep -q 'using HEAD~1' "$R/err"; then echo "ok missing base falls back"; else echo "FAIL missing base"; fail=1; fi
exit $fail
