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
# the walker inbox (#1057): weekly and deploy reach roles/ux/inbox.jsonl
IN=$ST/roles/ux/inbox.jsonl
n() { grep -c "\"source\": \"$1\"" "$IN" 2>/dev/null || true; }
rm -rf "$ST/roles" "$ST/ux-walk-last" "$ST/ux-walk-pending"; : >"$OPENF"
run --deploy-check
chk "inbox: deploy-check seeding queues nothing" '[ ! -e "$IN" ]'
lines 299
run --deploy-check
chk "inbox: 299 lines (below 300) queues nothing" '[ ! -e "$IN" ]'
lines 1
run --deploy-check
chk "inbox: 300 lines queues one deploy entry, untriaged, valid JSON" '[ "$(n deploy)" = 1 ] && python3 -I -c "import json,sys; e=json.loads(open(sys.argv[1]).readline()); assert e[\"triaged\"] is False and e[\"run_id\"].startswith(\"deploy-\") and e[\"source\"]==\"deploy\"" "$IN"'
echo "UX walk due (part of #914)" >"$OPENF"
run --deploy-check
chk "inbox: a 2nd deploy-check (walk not done, card open) adds none, files no card" '[ "$(n deploy)" = 1 ] && [ "$(adds)" = 2 ]'
: >"$OPENF"
run --weekly
chk "inbox: weekly queues a weekly entry next to it" '[ "$(n weekly)" = 1 ] && [ "$(n deploy)" = 1 ]'
rm -f "$IN"; echo "UX walk due (part of #914)" >"$OPENF"
run --weekly
chk "inbox: weekly queues even while a card is open" '[ "$(n weekly)" = 1 ]'
sed -i "s/\"triaged\": false/\"triaged\": \"x\"/" "$IN"
run --weekly
chk "inbox: after the walk ran (triaged), the next weekly queues again" '[ "$(n weekly)" = 2 ]'
rm -f "$IN"
run --weekly --dry-run
chk "inbox: dry run queues nothing" '[ ! -e "$IN" ] && echo "$OUT" | grep -q "would queue"'
# the walker run advances LAST (#1066): real trigger, fake runner
TR=$D/modules/claude/role-agents/trigger-role-agent.py
printf '#!/bin/bash\ncat >/dev/null; exit "${FAKE_RC:-0}"\n' >"$T/runner"; chmod +x "$T/runner"
# hermetic chain (a real flows run exits 3 on a low-RAM host, #1692): fake flows, agent, filer
printf '#!/bin/bash\n[ "${FAKE_RC:-0}" = 0 ] || exit "$FAKE_RC"\nmkdir -p "$1"; echo "{\\"findings\\": []}" >"$1/findings.json"\n' >"$T/flows"
printf '#!/bin/bash\necho "{}"\n' >"$T/agent"; printf '#!/bin/bash\ncat >/dev/null\n' >"$T/filer"
chmod +x "$T/flows" "$T/agent" "$T/filer"
trig() { OUT=$(STATE_DIR=$ST ROLE_RUNNER=$T/runner ROLE_FILER=/nonexistent UX_FLOWS=$T/flows UX_AGENT=$T/agent UX_FILER=$T/filer PACE_CMD='' FAKE_RC=${1:-0} python3 -I "$TR" ux 2>&1); }
rm -rf "$ST/roles" "$ST/ux-walk-pending"; : >"$OPENF"
git -C "$R" rev-parse HEAD >"$ST/ux-walk-last"
lines 300; HEADC=$(git -C "$R" rev-parse HEAD)
export HEADC  # read only inside single-quoted chk strings (SC2034)
run --deploy-check; : >"$ADDLOG"
trig 3
chk "last: RAM skip (rc 3) leaves LAST alone" '[ "$(cat $ST/ux-walk-last)" != "$HEADC" ]'
trig 0
chk "last: walker ok -> LAST = queued head" '[ "$(cat $ST/ux-walk-last)" = "$HEADC" ]'
run --deploy-check
chk "last: next deploy-check queues nothing, files no card" '[ "$(n deploy)" = 1 ] && [ "$(adds)" = 0 ] && echo "$OUT" | grep -q "< 300"'
# card path unchanged: a card filed now is promoted when closed
lines 300; run --weekly
chk "last: weekly still files the card, pending set" '[ "$(adds)" = 1 ] && [ -s "$ST/ux-walk-pending" ]'
# the walker walked a newer commit than the card; closing the card must not move LAST back
lines 1; NEWC=$(git -C "$R" rev-parse HEAD); echo "$NEWC" >"$ST/ux-walk-last"; export NEWC
run --deploy-check
chk "last: closed card never moves LAST back" '[ "$(cat $ST/ux-walk-last)" = "$NEWC" ] && [ ! -e "$ST/ux-walk-pending" ]'
echo "---"; echo "passed $P, failed $F"
[ $F -eq 0 ]
