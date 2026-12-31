#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2016
# #4512: the gsu success note posts once per card and run; a changed
# steps section is not counted as passed (no note, card stays pending).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
Q=${Q:-$D/tools/approval-queue}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
printf '#!/bin/sh\n[ "$1" = open-ask ] && exit 1\necho "$*" >> "$T/posts"\n' > "$T/sec"
chmod +x "$T/sec"
export T APPROVAL_QUEUE_TEST=1 REPO=OWNER/NAME SECRETARY_CMD=$T/sec \
  STATE_DIR=$T/state SUDO_LOG_DIR=$T/runs
mkdir -p "$T/runs/run1"
PLAN='## #9001 Title
$ gsu-check echo A
$ gsu-if-ok echo QUEUE-RESULT 9001 ok
$ gsu-if-fail echo QUEUE-RESULT 9001 FAILED
'
printf '%s\n' "$PLAN" > "$T/runs/run1/plan.md"
cat > "$T/runs/run1/run.log" <<'L'
== step 1 (gsu-check): echo A
| A
== step 1 exit 0
== step 2 (gsu-if-ok): echo QUEUE-RESULT 9001 ok
| QUEUE-RESULT 9001 ok
== step 2 exit 0
L
drive() {  # $1 = section text to look up; two passes like two queue runs
  python3 -I - "$Q" "$1" <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("aq", sys.argv[1])
s = importlib.util.spec_from_loader("aq", l); m = importlib.util.module_from_spec(s)
l.exec_module(m)
for _ in range(2):
    prev = m.passed_before(9001, sys.argv[2])
    if prev:
        m.note_pass_once(9001, prev)
PY
}
drive "$PLAN"
ok "same steps, 2 passes: one note" '[ "$(wc -l < "$T/posts")" = 1 ]'
rm -f "$T/posts"
drive "$PLAN"
ok "later pass, same run: no new note" '[ ! -s "$T/posts" ]'
rm -rf "$T/state" "$T/posts"
drive "${PLAN/echo A/echo B}"
ok "changed steps: no match, no note" '[ ! -s "$T/posts" ]'
[ "$fails" = 0 ] && echo PASS || { echo "FAILED: $fails"; exit 1; }
