#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests #4522: topic key per chat turn, newest topic first in
# recent.md, prompt rules, and a recorded gap case.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck disable=SC2034  # S is read by eval in t()
S=$ROOT/modules/comms-app/serve-comms-app.py
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
t "prompt: act first, never offer" \
  'grep -q "never offered" "$S" && grep -q "never write I can send that" "$S"'
t "prompt: newest topic only after a gap" \
  'grep -q "30+ min) a new message is about its" "$S"'
python3 -I - "$ROOT/modules/comms-app" <<'PY' || fail=1
import sys
sys.path.insert(0, sys.argv[1])
import chat_topics as c
bad = 0
def chk(n, cond):
    global bad
    print(("ok   " if cond else "FAIL ") + n)
    bad += (not cond)
T = 1_000_000
rows = [
 {"q": "why is the router slow on #3498", "a": "A", "at": "t1", "ts": T},
 {"q": "and what about the deploy pipeline timing out lately", "a": "B", "at": "t2", "ts": T + 60},
]
prev = c.replay(rows)
chk("card ref is the key", prev[0][1] == "#3498")
chk("deploy turn is its own topic", prev[1][1] != "#3498")
chk("short follow-up inside gap keeps topic",
    c.assign("ok do it", prev, T + 120) == prev[1][1])
chk("older topic named -> recalled",
    c.assign("back to the deploy pipeline", prev, T + 4000) == prev[1][1])
k = c.assign("what do you think I want", prev, T + 4000)
chk("after gap, no match -> new topic", k not in (prev[0][1], prev[1][1]))
rows.append({"q": "what do you think I want", "a": "", "at": "t3", "ts": T + 4000})
out = "\n".join(c.render(rows[:-1], k, T + 4000))
cur = out.split("Older topics")[0]
chk("current block holds no older turn", "router" not in cur and "deploy" not in cur)
chk("older topics are indexed", "Older topics" in out and "#3498" in out)
chk("gap is stated", "gap since the last turn: 65 min" in out)
o2 = c.render(rows[:2], prev[1][1], T + 200).__str__()
a, _, b = o2.partition("Older topics")
chk("a topic in use is not also in the older index", "deploy" in a and "deploy" not in b)
sys.exit(1 if bad else 0)
PY
exit $fail
