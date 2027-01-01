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
[ "$s" = "- Delegate ledger: 1 dead, oldest pending 60 min (dl-00000001); re-queue: tools/file-delegate-cards --requeue dl-00000004" ] && [ $rc = 0 ] && ok "summary at 60 min" || no "summary: $s rc=$rc"
s=$("$R/tools/delegate-ledger" --summary --now 4700); rc=$?
echo "$s" | grep -q "OVER 60" && [ $rc = 1 ] && ok "over 60 min exits 1" || no "over: $s rc=$rc"
"$R/tools/file-delegate-cards" --requeue dl-00000004 >/dev/null
"$R/tools/delegate-ledger" --now 4600 | grep -q '^dl-00000004 pending ' && ok "requeue clears dead" || no "requeue"
# SESSION FACTS shows the summary line (#4834)
f=$(SESSION_HEADLESS=0 HOME=$T XDG_STATE_HOME=$T CLAUDE_PROJECT_DIR=$R PROJECT_DIR=$R sh "$R/modules/claude/continuous-work/show-session-facts.sh" 2>/dev/null)
echo "$f" | grep -q '^- Delegate ledger: ' && ok "session facts line" || no "facts: $(echo "$f" | head -3)"
exit $fail
