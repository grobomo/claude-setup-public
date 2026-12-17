#!/bin/bash
# Offline tests for tools/file-ux-walk-card (#961). A throwaway git
# repo; the card commands are fakes that log. S= overrides the script.
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/file-ux-walk-card"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.org
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.org
R=$T/repo; ST=$T/state; ADDLOG=$T/add.log; OPENF=$T/open.txt
mkdir -p "$R/modules/comms-app" "$ST"
git init -q -b main "$R"
echo x >"$R/modules/comms-app/a.js"; git -C "$R" add -A; git -C "$R" commit -qm base
cat >"$T/add" <<'EOS'
#!/bin/bash
echo "ADD $1" >>"$ADDLOG"; cat "$2" >>"$ADDLOG"
EOS
cat >"$T/open" <<'EOS'
#!/bin/bash
cat "$OPENF" 2>/dev/null; true
EOS
chmod +x "$T/add" "$T/open"
export ADDLOG OPENF
run() { OUT=$(REPO_DIR=$R STATE_DIR=$ST OPEN_CMD=$T/open ADD_CMD=$T/add "$S" "$@" 2>&1); RC=$?; export RC; }
adds() { grep -c '^ADD ' "$ADDLOG" 2>/dev/null || true; }
lines() { # lines N: commit N added lines in comms-app, subject "(#PR)"
  seq 1 "$1" >>"$R/modules/comms-app/a.js"
  git -C "$R" add -A; git -C "$R" commit -qm "change $1 (#77)"; }

: >"$ADDLOG"
run; chk "no mode -> usage, exit 2" '[ $RC = 2 ]'
run --deploy-check
chk "state missing: deploy-check seeds, no card" '[ "$(adds)" = 0 ] && [ -s "$ST/ux-walk-last" ] && echo "$OUT" | grep -q seeded'
lines 299
run --deploy-check
chk "299 lines (below 300): no card" '[ "$(adds)" = 0 ] && echo "$OUT" | grep -q "299 lines"'
lines 1
run --deploy-check
chk "300 lines: one card, label path, PR named" '[ "$(adds)" = 1 ] && grep -q "ADD UX walk due (part of #914)" "$ADDLOG" && grep -q "#77" "$ADDLOG" && grep -q "300 lines" "$ADDLOG"'
echo "UX walk due (part of #914)" >"$OPENF"
run --deploy-check; run --weekly
chk "a card is open: no second card (both modes)" '[ "$(adds)" = 1 ] && echo "$OUT" | grep -q "already open"'
: >"$OPENF"
run --deploy-check
chk "card closed: pending promoted, 0 lines since -> no card" '[ "$(adds)" = 1 ] && [ "$(cat "$ST/ux-walk-last")" = "$(git -C "$R" rev-parse HEAD)" ]'
echo hi >"$R/other.txt"; git -C "$R" add -A; git -C "$R" commit -qm other
run --weekly
chk "weekly: card files even with no UI change" '[ "$(adds)" = 2 ] && grep -q "Weekly walk" "$ADDLOG"'
rm -f "$ST/ux-walk-last" "$ST/ux-walk-pending"; : >"$ADDLOG"
run --weekly
chk "weekly, state missing: card says no earlier walk" '[ "$(adds)" = 1 ] && grep -q "No earlier walk" "$ADDLOG"'
: >"$ADDLOG"; rm -f "$ST/ux-walk-pending"
run --weekly --dry-run
chk "dry run prints the card, files nothing" '[ "$(adds)" = 0 ] && echo "$OUT" | grep -q "DRY RUN" && [ ! -e "$ST/ux-walk-pending" ]'
run --mark-done
chk "--mark-done writes HEAD" '[ "$(cat "$ST/ux-walk-last")" = "$(git -C "$R" rev-parse HEAD)" ]'
run --mark-done nosuchcommit
chk "--mark-done bad commit fails" '[ $RC = 1 ]'
echo "Other card" >"$OPENF"; : >"$ADDLOG"; rm -f "$ST/ux-walk-last"
run --weekly
chk "an unrelated open card does not block" '[ "$(adds)" = 1 ]'
echo "---"; echo "passed $P, failed $F"
[ $F -eq 0 ]
