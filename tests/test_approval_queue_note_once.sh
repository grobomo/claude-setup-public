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
# changed steps after a pass: real queue-ask, no note, card stays
# pending (planned again, not moved)
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
R=$T/repo; mkdir -p "$R/wiki/queue" "$T/st2" "$T/runs2/20261215-050636"
printf '# TOTP\n/bin/true x\n' > "$R/wiki/queue/10.steps"
printf '/bin/true\n' > "$R/wiki/queue/allowlist.txt"
g() { git -C "$R" -c user.name=t -c user.email=t@x "$@"; }
git init -q --bare "$T/origin.git"
g init -q -b main && g remote add origin "$T/origin.git"
g add -A && g commit -qm a && g push -q origin HEAD:main && g fetch -q
cat > "$T/gh" <<'G'
#!/bin/sh
[ "$1 $2" = "pr list" ] && { echo "[]"; exit 0; }
case "$*" in *comments*) echo "[]";; *) echo "[]";; esac
G
cat > "$T/board" <<'B'
#!/bin/sh
case "$1" in
  list) echo "#10 [Pending approval] TOTP install";;
  add) echo "Queued: #900 x";;
  move) echo "$2 $3" >> "$T/st2/moves";;
esac
B
chmod +x "$T/gh" "$T/board"
export REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board GH=$T/gh \
  PLANS_DIR=$T/plans2 STATE_DIR=$T/st2 SUDO_LOG_DIR=$T/runs2
RD=$T/runs2/20261215-050636
"$Q" plan 10 > "$RD/plan.md" 2>/dev/null
{ echo "== step 1 (gsu-check): /bin/true x"; echo "== step 1 exit 0"
  echo "== step 2 (gsu-if-ok): echo QUEUE-RESULT 10 ok"
  echo "== step 2 exit 0"; } > "$RD/run.log"
printf '# TOTP\n/bin/true changed\n' > "$R/wiki/queue/10.steps"
g add -A && g commit -qm b && g push -q origin HEAD:main && g fetch -q
rm -f "$T/posts"
"$Q" queue-ask >/dev/null 2>&1
ok "changed steps: no note posted" '! grep -q "passed" "$T/posts" 2>/dev/null'
ok "changed steps: card not moved" '[ ! -s "$T/st2/moves" ]'
ok "changed steps: pair not recorded" '! grep -q "^10 " "$T/st2/approval-queue-noted" 2>/dev/null'
[ "$fails" = 0 ] && echo PASS || { echo "FAILED: $fails"; exit 1; }
