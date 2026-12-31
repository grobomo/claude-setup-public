#!/bin/bash
# Test #3887: a p0-of-N card that closes or needs the user gets exactly
# one note on the P0 card across one router tick plus one clock-job run
# (the router no longer posts close/needs-you notes; the job does).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      notes: $(cat "$T/notes" 2>/dev/null)"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/state" "$T/xdg/claude-setup"
# router "act note ..." and job "say #N TEXT" both append to one file
printf '#!/bin/bash\necho "router $*" >>"%s/notes"\n' "$T" >"$T/bin/act"
printf '#!/bin/bash\necho "job $*" >>"%s/notes"\n' "$T" >"$T/bin/post"
printf '#!/bin/bash\necho "[{\\"state\\":\\"MERGED\\",\\"url\\":\\"https://x/pull/55\\"}]"\n' >"$T/bin/prs"
printf '#!/bin/bash\ncat "%s/cards"\n' "$T" >"$T/bin/board"
printf '#!/bin/bash\necho "[{\\"number\\":55,\\"title\\":\\"#11 Do it\\"}]"\n' >"$T/bin/gh"
chmod +x "$T"/bin/*
export ROUTE_ACT_CMD=$T/bin/act ROUTE_PRS_CMD=$T/bin/prs ROUTE_DB=$T/routes.db
export XDG_STATE_HOME=$T/xdg ROUTE_WORKERS=w1 S
export BOARD_CMD=$T/bin/board GH_CMD=$T/bin/gh POST_CMD=$T/bin/post
# both the router state dir and the job state dir hold readable state
export STATE_DIR=$T/state
echo '{}' >"$T/state/split-event-notes.json"
cat >"$T/drive.py" <<'P'
import importlib.machinery, importlib.util, json, os, sys
l = importlib.machinery.SourceFileLoader("r", os.environ["S"])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("r", l)); l.exec_module(m)
r = m.Router(False)
cards = json.load(open(sys.argv[1]))
r.card_by_num = {c["number"]: c for c in cards}
# one router tick's event step, if the router still has one
fn = getattr(r, "split_event_notes", None)
if fn:
    fn(cards)
P
tick() { python3 -I "$T/drive.py" "$T/cards" >"$T/tick.log" 2>&1; python3 -I "$D/tools/post-p0-card-events" --p0 9 2>>"$T/tick.log"; }
mk() { printf '[{"number":11,"status":"%s","title":"Do it (part of #9)","labels":["p0-of-9"],"state":"%s"}]' "$1" "$2" >"$T/cards"; }
mk Now OPEN; tick   # the job records the board first; nothing posts
mk Done CLOSED; tick
chk "close: exactly one note in all" '[ "$(wc -l <"$T/notes")" = 1 ]'
chk "close: it is the job note, suffix stripped, with PR" 'grep -qx "job say --no-ask --as L4 service #9 #11 Do it: closed (PR 55)" "$T/notes"'
tick
chk "second tick: still one note" '[ "$(wc -l <"$T/notes")" = 1 ]'
rm -f "$T/notes"
mk "Waiting on user" OPEN; tick
chk "needs-you: exactly one note, from the job" '[ "$(wc -l <"$T/notes")" = 1 ] && grep -qx "job say --no-ask --as L4 service #9 #11 Do it: needs you: Waiting on user" "$T/notes"'
echo "passed $P failed $F"; [ "$F" = 0 ]
