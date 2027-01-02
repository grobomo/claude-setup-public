#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #5002: one clock sweep labels open cards the filers missed.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T DELEGATE_BOARD=$T/board DELEGATE_FIND_ANY=$T/find
export DELEGATE_CARDS_CMD=$T/cards ROUTE_ACT=$T/act LOG_P0_ACTION=$T/lg
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
echo '{"card": 1728}' > "$T/P0"
printf '#!/bin/sh\nexit 0\n' > "$T/find"
# the act stub records the label like adopt does
printf '#!/bin/sh\necho "$*" >> "$STATE_DIR/acts"\nexit 0\n' > "$T/act"
printf '#!/bin/sh\necho "$*" >> "$STATE_DIR/logs"\n' > "$T/lg"
printf '#!/bin/sh\ncat "$STATE_DIR/cards.json"\n' > "$T/cards"
chmod +x "$T"/find "$T"/act "$T"/lg "$T"/cards
cat > "$T/cards.json" <<'J'
[{"number":1728,"state":"OPEN","status":"Queued","labels":[],"title":"P0"},
 {"number":4945,"state":"OPEN","status":"Queued","labels":[],"title":"dl-aaaaaaaa: x (part of #1728)"},
 {"number":4960,"state":"OPEN","status":"Queued","labels":[],"title":"y (part of #4945)"},
 {"number":4994,"state":"OPEN","status":"Queued","labels":["P1"],"title":"dl-bbbbbbbb: user job"},
 {"number":5,"state":"OPEN","status":"Queued","labels":[],"title":"plain"},
 {"number":6,"state":"OPEN","status":"Done","labels":[],"title":"z (part of #1728)"},
 {"number":7,"state":"OPEN","status":"Queued","labels":["manager"],"title":"m (part of #1728)"},
 {"number":8,"state":"OPEN","status":"Queued","labels":["p0-of-1728"],"title":"h (part of #1728)"}]
J
printf '{"key":"dl-bbbbbbbb","t":1000,"text":"Plan: user job. Steps: 1. a","priority":"user"}\n' > "$T/delegate.jsonl"
F=$R/tools/file-delegate-cards
"$F" --clock --now 1500 > "$T/out" 2>&1
a() { grep -c "^adopt $1 1728" "$T/acts" 2>/dev/null; }
[ "$(a 4945)" = 1 ] && ok "pre-helper part of P0" || no "4945"
[ "$(a 4994)" = 1 ] && ok "user key" || no "4994"
[ "$(a 4960)" = 0 ] && ok "part of an unlabelled card: first sweep leaves it" || no "4960 early"
for n in 5 6 7 8 1728; do [ "$(a $n)" = 0 ] || no "wrongly labelled $n"; done
[ "$(wc -l < "$T/logs")" = 1 ] && ok "one summary log row" || no "log rows"
# second sweep: cards now labelled in the board -> nothing changes
sed -i 's/"labels":\[\],"title":"dl-aaaaaaaa/"labels":["p0-of-1728"],"title":"dl-aaaaaaaa/;s/"labels":\["P1"\]/"labels":["P1","p0-of-1728"]/' "$T/cards.json"
: > "$T/acts"; : > "$T/logs"
"$F" --clock --now 1500 > "$T/out" 2>&1
[ "$(a 4945)$(a 4994)" = 00 ] && ok "second sweep: no repeat" || no "repeat"
[ "$(a 4960)" = 1 ] && ok "chain part-of labelled once parent is" || no "4960 chain"
: > "$T/acts"; sed -i 's/"labels":\[\],"title":"y/"labels":["p0-of-1728"],"title":"y/' "$T/cards.json"
"$F" --clock --now 1500 > "$T/out" 2>&1
[ ! -s "$T/acts" ] && ok "third sweep: nothing" || no "not idempotent"
# done condition (live check): 0 left after the sweep
"$F" --sweep-left > "$T/left" 2>&1
[ $? = 0 ] && ok "sweep-left 0 when all labelled" || no "left: $(cat "$T/left")"
sed -i 's/"labels":\["p0-of-1728"\],"title":"y/"labels":[],"title":"y/' "$T/cards.json"
"$F" --sweep-left > "$T/left" 2>&1
[ $? = 1 ] && grep -q "4960" "$T/left" && ok "sweep-left names an unlabelled card" || no "left2: $(cat "$T/left")"
# board lint: direct part of the open P0 card
out=$(python3 -I - "$R/tools/board" <<'P'
import importlib.machinery, sys
b = importlib.machinery.SourceFileLoader("board", sys.argv[1]).load_module()
c=lambda n,t,l:{"content":{"number":n},"title":t,"labels":l,"state":"OPEN","status":"Queued"}
print("\n".join(b.p0_label_gaps([c(1728,"P0",[]),c(9,"A (part of #1728)",[])],"O/R")))
P
)
case "$out" in "#9 is part of #1728"*) ok "lint flags direct P0 part";; *) no "lint: $out";; esac
# #5107: user key card: P1 + p0-of-P from one sweep; P1 only with no P0
cat > "$T/cards.json" <<'J'
[{"number":1728,"state":"OPEN","status":"Queued","labels":[],"title":"P0"},
 {"number":20,"state":"OPEN","status":"Queued","labels":["worker-ok"],"title":"dl-bbbbbbbb: unlabelled"},
 {"number":21,"state":"OPEN","status":"Queued","labels":["p0-of-1728"],"title":"dl-bbbbbbbb: has p0 only"}]
J
cat > "$T/lint.py" <<'P'
import importlib.machinery, json, os, sys
b = importlib.machinery.SourceFileLoader("board", sys.argv[1]).load_module()
rows = json.load(open(sys.argv[2]))
ev = [{"content": {"number": r["number"]}, "title": r["title"], "labels": r["labels"],
       "state": r["state"], "status": r["status"]} for r in rows]
print("\n".join(b.user_key_label_gaps(ev, "O/R", {"dl-bbbbbbbb"})))
P
L=$(python3 -I "$T/lint.py" "$R/tools/board" "$T/cards.json")
case "$L" in *"#20 user key card lacks P1, p0-of-1728"*"#21 user key card lacks P1"*) ok "lint flags unlabelled user keys";; *) no "lint1: $L";; esac
printf '#!/bin/sh\necho "$*" >> "$STATE_DIR/acts"\nexit 0\n' > "$T/act"
: > "$T/acts"
"$F" --clock --now 1500 > "$T/out" 2>&1
grep -q "^label 20 P1" "$T/acts" && grep -q "^adopt 20 1728" "$T/acts" && ok "one sweep: P1 + p0-of" || no "sweep20: $(cat "$T/acts")"
grep -q "^label 21 P1" "$T/acts" && ! grep -q "^adopt 21" "$T/acts" && ok "has p0-of: only P1 added" || no "sweep21"
sed -i 's/"labels":\["worker-ok"\]/"labels":["worker-ok","P1","p0-of-1728"]/;s/"labels":\["p0-of-1728"\]/"labels":["P1","p0-of-1728"]/' "$T/cards.json"
: > "$T/acts"; "$F" --clock --now 1500 > "$T/out" 2>&1
[ ! -s "$T/acts" ] && ok "second sweep changes nothing" || no "repeat2"
[ -z "$(python3 -I "$T/lint.py" "$R/tools/board" "$T/cards.json")" ] && ok "lint clean after sweep" || no "lint2"
# no P0 open: P1 only
rm "$T/P0"
sed -i 's/"labels":\["worker-ok","P1","p0-of-1728"\]/"labels":["worker-ok"]/' "$T/cards.json"
: > "$T/acts"; "$F" --clock --now 1500 > "$T/out" 2>&1
grep -q "^label 20 P1" "$T/acts" && ! grep -q adopt "$T/acts" && ok "no P0: P1 only" || no "nop0: $(cat "$T/acts")"
exit $fail
