#!/bin/bash
# Offline test for #3801: one note on the P0 card when a p0-of-N card
# closes (names the PR) or needs the user; each event posts once.
# #3824: no readable state file seeds all keys, posts nothing; at most
# SPLIT_EVENT_NOTES_MAX notes per tick.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/state"
printf '#!/bin/bash\necho "$*" >>"%s/notes"\n' "$T" >"$T/bin/act"
cat >"$T/bin/prs" <<EOF
#!/bin/bash
echo "\$*" >>"$T/prs-calls"
echo '[{"state":"MERGED","url":"https://x/pull/55","merged":"2026-12-28T00:00:00Z"}]'
EOF
chmod +x "$T"/bin/*
export ROUTE_ACT_CMD=$T/bin/act ROUTE_PRS_CMD=$T/bin/prs STATE_DIR=$T/state
export ROUTE_DB=$T/routes.db XDG_STATE_HOME=$T/xdg ROUTE_WORKERS=w1 S
mkdir -p "$T/xdg/claude-setup"
SF=$T/state/split-event-notes.json
echo '{}' >"$SF"  # old cases: a readable file, so no seed
cat >"$T/drive.py" <<'P'
import importlib.machinery, importlib.util, json, os, sys
l = importlib.machinery.SourceFileLoader("r", os.environ["S"])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("r", l)); l.exec_module(m)
r = m.Router(False)
cards = json.loads(sys.argv[1])
r.card_by_num = {c["number"]: c for c in cards}
r.split_event_notes(cards)
if len(sys.argv) > 2:
    r.split_event_note(r.card_by_num[int(sys.argv[2])], "needs you: " + sys.argv[3], "flag")
P
run() { LOG=$(python3 -I "$T/drive.py" "$@" 2>&1); OUT=$(cat "$T/notes" 2>/dev/null); }
mk() { printf '[{"number":%s,"status":"%s","title":"Do it (part of #9)","labels":["p0-of-9"],"state":"OPEN"}]' "$1" "$2"; }
run "$(mk 11 Done)"
chk "C1 closed: one note on #9 with the PR" '[ "$(wc -l <"$T/notes")" = 1 ] && [[ $OUT == "note 9 #11 Do it: closed, PR https://x/pull/55" ]]'
run "$(mk 11 Done)"
chk "C2 repeat: nothing new" '[ "$(wc -l <"$T/notes")" = 1 ]'
chk "C3 repeat: no PR lookup for a posted key" '[ "$(wc -l <"$T/prs-calls")" = 1 ]'
rm -f "$T/notes"
run "$(mk 12 'Waiting on user')"
chk "W1 Waiting on user: one note" '[ "$(wc -l <"$T/notes")" = 1 ] && [[ $OUT == "note 9 #12 Do it: needs you: waiting on user" ]]'
run "$(mk 12 'Waiting on user')"
chk "W2 repeat: nothing new" '[ "$(wc -l <"$T/notes")" = 1 ]'
rm -f "$T/notes"
run "$(mk 13 'Pending approval')"
chk "A1 Pending approval: one note" '[[ $OUT == "note 9 #13 Do it: needs you: pending approval" ]]'
run "$(mk 13 'Pending approval')"
chk "A2 repeat: nothing new" '[ "$(wc -l <"$T/notes")" = 1 ]'
rm -f "$T/notes"
run "$(mk 14 Now)" 14 "bad key"
chk "F1 flag: one note with the reason" '[[ $OUT == "note 9 #14 Do it: needs you: bad key" ]]'
run "$(mk 14 Now)" 14 "bad key"
chk "F2 repeat: nothing new" '[ "$(wc -l <"$T/notes")" = 1 ]'
rm -f "$T/notes"
run '[{"number":15,"status":"Done","title":"Plain","labels":[],"state":"OPEN"},{"number":16,"status":"Now","title":"t","labels":["p0-of-9"]}]'
chk "N1 no p0-of label or no event: no note" '[ ! -s "$T/notes" ]'
rm -f "$T/notes"
many() { python3 -c "import json,sys; print(json.dumps([{'number':100+i,'status':'Done','title':'t','labels':['p0-of-9'],'state':'CLOSED'} for i in range(int(sys.argv[1]))]))" "$1"; }
nk() { python3 -c "import json,sys; print(len(json.load(open(sys.argv[1]))))" "$SF"; }
rm -f "$SF"; run "$(many 20)"
chk "S1 no state file: 0 notes, 20 keys, seed line" '[ ! -s "$T/notes" ] && [ "$(nk)" = 20 ] && [[ $LOG == *"event notes: seeded 20 keys, no notes posted"* ]]'
echo '[1,2]' >"$SF"; run "$(many 20)"
chk "S2 state not a JSON object: same" '[ ! -s "$T/notes" ] && [ "$(nk)" = 20 ] && [[ $LOG == *"event notes: seeded 20 keys, no notes posted"* ]]'
echo '{}' >"$SF"; export SPLIT_EVENT_NOTES_MAX=5
run "$(many 8)"
chk "M1 8 new events, cap 5: 5 notes" '[ "$(wc -l <"$T/notes")" = 5 ]'
run "$(many 8)"
chk "M2 next tick: the other 3" '[ "$(wc -l <"$T/notes")" = 8 ] && [ "$(sort -u "$T/notes" | wc -l)" = 8 ]'
unset SPLIT_EVENT_NOTES_MAX
echo "passed $P failed $F"; [ "$F" = 0 ]
