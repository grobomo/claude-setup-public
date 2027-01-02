#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4834: tools/delegate-ledger gives one state per delegate key.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T
fail=0
ok() { echo "ok - $1"; }
no() { echo "FAIL - $1"; fail=1; }
cat > "$T/delegate.jsonl" <<'J'
{"key":"dl-00000001","t":1000,"text":"Plan: build A. Steps: 1. a"}
{"key":"dl-00000002","t":1000,"text":"just a note for the planner"}
{"key":"dl-00000003","t":1000,"text":"Job: build C. Done when: x"}
{"key":"dl-00000003","t":1100,"done":true}
{"key":"dl-00000004","t":1000,"text":"Plan: build D. Steps: 1. d"}
{"key":"dl-00000005","t":1000,"text":"Plan: build E. Done when: y"}
not json
J
cat > "$T/delegate-cards.jsonl" <<'J'
{"key":"dl-00000003","t":1050,"state":"carded","card":"7"}
{"key":"dl-00000004","t":1050,"state":"dead","reason":"refused: twin"}
J
out=$("$R/tools/delegate-ledger" --now 4600)
echo "$out" | grep -q '^dl-00000001 pending 60 build A\.$' && ok "full spec pending" || no "pending: $out"
echo "$out" | grep -q '^dl-00000002 pending planner: not a full spec' && ok "non-full has reason" || no "planner: $out"
echo "$out" | grep -q '^dl-00000003 folded #7 done' && ok "folded" || no "folded: $out"
echo "$out" | grep -q '^dl-00000004 dead refused: twin' && ok "dead" || no "dead: $out"
printf '9\tdl-00000005: build E.\n' > "$T/titles"
"$R/tools/delegate-ledger" --now 4600 --titles "$T/titles" | grep -q '^dl-00000005 carded #9' && ok "board title carded" || no "title"
s=$("$R/tools/delegate-ledger" --summary --now 4600); rc=$?
[ "$s" = "- Delegate ledger: 1 dead, oldest pending 60 min (dl-00000001); user keys pending over 10 min: 0; funnel filed 2 carded 0 started 0 merged 1; re-queue: tools/file-delegate-cards --requeue dl-00000004" ] && [ $rc = 0 ] && ok "summary at 60 min" || no "summary: $s rc=$rc"
s=$("$R/tools/delegate-ledger" --summary --now 4700); rc=$?
echo "$s" | grep -q "OVER 60" && [ $rc = 1 ] && ok "over 60 min exits 1" || no "over: $s rc=$rc"
"$R/tools/file-delegate-cards" --requeue dl-00000004 >/dev/null
"$R/tools/delegate-ledger" --now 4600 | grep -q '^dl-00000004 pending ' && ok "requeue clears dead" || no "requeue"
# SESSION FACTS shows the summary line (#4834)
f=$(SESSION_HEADLESS=0 HOME=$T XDG_STATE_HOME=$T CLAUDE_PROJECT_DIR=$R PROJECT_DIR=$R sh "$R/modules/claude/continuous-work/show-session-facts.sh" 2>/dev/null)
echo "$f" | grep -q '^- Delegate ledger: ' && ok "session facts line" || no "facts: $(echo "$f" | head -3)"
# #4871: the facts line counts a card made by hand (board copy title) as carded
T2=$(mktemp -d); trap 'rm -rf "$T" "$T2"' EXIT
now=$(date +%s)
printf '{"key":"dl-0000000a","t":%s,"text":"Plan: build A. Steps: 1. a"}\n{"key":"dl-0000000b","t":%s,"text":"Plan: build B. Steps: 1. b"}\n' $((now-7200)) $((now-3600)) > "$T2/delegate.jsonl"
run_facts() { SESSION_HEADLESS=0 HOME=$T2 XDG_STATE_HOME=$T2 STATE_DIR=$T2 BOARD_CARDS_CACHE=$1 CLAUDE_PROJECT_DIR=$R PROJECT_DIR=$R sh "$R/modules/claude/continuous-work/show-session-facts.sh" 2>/dev/null | grep '^- Delegate ledger: '; }
echo '{"items":[{"number":11,"title":"dl-0000000a: build A","state":"CLOSED"}]}' > "$T2/cache.json"
f=$(run_facts "$T2/cache.json")
echo "$f" | grep -q 'oldest pending [0-9]* min (dl-0000000b)' && ok "facts: hand-made card not pending" || no "facts cache: $f"
echo '{"items":[]}' > "$T2/empty.json"
f=$(run_facts "$T2/empty.json")
echo "$f" | grep -q '(dl-0000000a)' && ok "facts: no card -> oldest pending" || no "facts empty: $f"
exit $fail
