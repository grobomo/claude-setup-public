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
drive() {  # $1 = plan text; run the real `after` path (queue_ask/after)
  printf '%s\n' "$1" > "$T/runs/run1/plan.md"
  "$Q" after run1 >/dev/null 2>&1
}
posts() { grep -c "note\|say" "$T/posts" 2>/dev/null || echo 0; }
drive "$PLAN"; drive "$PLAN"
ok "after twice, same run: one note" '[ "$(posts)" = 1 ]'
rm -f "$T/posts"
drive "$PLAN"
ok "third after: no new note" '[ ! -s "$T/posts" ]'
rm -rf "$T/state" "$T/posts"
# plan call site: a new run of the same steps, queue skips it
mkdir -p "$T/runs/run2"; cp "$T/runs/run1/"* "$T/runs/run2/"
"$Q" after run2 >/dev/null 2>&1
ok "new run id, same card: a new pair posts" '[ "$(posts)" = 1 ]'
[ "$fails" = 0 ] && echo PASS || { echo "FAILED: $fails"; exit 1; }
