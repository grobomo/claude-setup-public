#!/bin/bash
# Offline test of cover() in check-office.py (#4802): a PR alert
# stays quiet while an open delegate owns it. S=path overrides script.
D=$(cd "$(dirname "$0")/../../../.." && pwd)
S=${S:-"$D/modules/claude/office-watchdog/check-office.py"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/state"
export STATE_DIR=$T/state SECRETARY_DB=$T/s.db BOARD_CARDS_CACHE=$T/cards.json
NOW=1800000000
PB="OLD PR: #4210 PR 4300 open 5 h (limit 4)"
# cover KEY PROBLEM -> prints the cover tuple (or None)
cv() { python3 -I - "$S" "$1" "$2" <<'P'
import importlib.util as u, sys
sp = u.spec_from_file_location("co", sys.argv[1]); m = u.module_from_spec(sp); sp.loader.exec_module(m)
k = sys.argv[2]
print(m.cover(1800000000, k, sys.argv[3], "watchdog: " + k))
P
}
dl() { echo "{\"key\":\"$1\",\"t\":$2,\"text\":\"$3\"}" >>"$T/state/delegate.jsonl"; }
card() { echo "{\"items\":[{\"title\":\"$1 plan\",\"state\":\"$2\",\"status\":\"$3\"}]}" >"$T/cards.json"; }
defer() { python3 -I - "$T/s.db" "$1" "$2" "$3" <<'P'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE IF NOT EXISTS items(id INTEGER PRIMARY KEY, title TEXT, status TEXT, note TEXT, closed_at TEXT)")
c.execute("INSERT INTO items(title,status,note,closed_at) VALUES(?,?,?,?)",
          ("watchdog: worker:" + sys.argv[2], "deferred", sys.argv[3], sys.argv[4]))
c.commit()
P
}
F=0
chk() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1: $OUT"; F=1; fi; }
K="worker:$PB"
OUT=$(cv "$K" "$PB"); chk "no delegate: no cover" '[ "$OUT" = None ]'
dl dl-aaaaaaa1 $((NOW-100)) "fix PR 4300 stuck"
card dl-aaaaaaa1 OPEN Queued
OUT=$(cv "$K" "$PB"); chk "owner by PR number" 'grep -q "owner.*dl-aaaaaaa1" <<<"$OUT"'
OUT=$(cv "worker:OTHER" "OLD PR: #99 PR 98 open 5 h"); chk "other PR not covered" '[ "$OUT" = None ]'
OUT=$(cv "worker:X" "DISK: full PR 4300"); chk "non-PR alert not owner-matched" '[ "$OUT" = None ]'
defer "DISK: full" "deferred to dl-aaaaaaa1" "2027-01-01T00:00:00Z"
OUT=$(cv "worker:DISK: full" "DISK: full"); chk "deferred key quiet (note names owner)" 'grep -q "defer.*dl-aaaaaaa1" <<<"$OUT"'
card dl-aaaaaaa1 CLOSED Done
OUT=$(cv "$K" "$PB"); chk "owner card closed: re-alerts" '[ "$OUT" = None ]'
dl dl-aaaaaaa1 $((NOW-50)) ""; echo '{"key":"dl-aaaaaaa1","t":1,"done":true}' >>"$T/state/delegate.jsonl"
card dl-aaaaaaa1 OPEN Queued
OUT=$(cv "$K" "$PB"); chk "owner done: re-alerts" '[ "$OUT" = None ]'
dl dl-bbbbbbb2 $((NOW-3*3600)) "PR 4300 again"; echo '{"items":[]}' >"$T/cards.json"
OUT=$(cv "$K" "$PB"); chk "owner uncarded 3 h: alert, worded" 'grep -q "nocard.*dl-bbbbbbb2 has no card after 3 h" <<<"$OUT"'
grep -v bbbbbbb2 "$T/state/delegate.jsonl" >"$T/d2"; mv "$T/d2" "$T/state/delegate.jsonl"
dl dl-ccccccc3 $((NOW-600)) "PR 4300 new"; rm -f "$T/s.db"
OUT=$(cv "$K" "$PB"); chk "owner under 60 min, no card yet: quiet" 'grep -q "owner.*dl-ccccccc3" <<<"$OUT"'
rm -f "$T/state/delegate.jsonl"
defer "$PB" "no key" "$(date -u -d @$((NOW-1800)) +%FT%TZ)"
OUT=$(cv "$K" "$PB"); chk "deferred 30 min ago: quiet" 'grep -q recent <<<"$OUT"'
# #4888: first-sorted key uncarded, a later one carded -> owner
rm -f "$T/s.db"
dl dl-11111111 $((NOW-5*3600)) "PR 4300 old"
dl dl-22222222 $((NOW-2*3600)) "PR 4300 older"
dl dl-99999999 $((NOW-9*3600)) "PR 4300 carded"
echo '{"items":[{"title":"dl-99999999 plan","state":"OPEN","status":"Queued"}]}' >"$T/cards.json"
OUT=$(cv "$K" "$PB"); chk "later carded key owns (#4888)" 'grep -q "owner.*dl-99999999" <<<"$OUT"'
echo '{"items":[]}' >"$T/cards.json"
OUT=$(cv "$K" "$PB"); chk "only uncarded: oldest named (#4888)" 'grep -q "nocard.*dl-99999999 has no card after 9 h" <<<"$OUT"'
rm -f "$T/state/delegate.jsonl"
dl dl-33333333 $((NOW-9*3600)) "earlier cases: 4300"
OUT=$(cv "$K" "$PB"); chk "bare number mention: not owner (#4888)" '[ "$OUT" = None ]'
rm -f "$T/state/delegate.jsonl"
# escalate(): owned alert files nothing; uncarded owner files worded item
es() { WATCHDOG_ESCALATE=1 python3 -I - "$S" <<'P'
import importlib.util as u, sys
sp = u.spec_from_file_location("co", sys.argv[1]); m = u.module_from_spec(sp); sp.loader.exec_module(m)
got = []
m.send = lambda a: (got.append(a) or (0, ""))
m.action = lambda *a: "item"
k, pr = "worker:OLD PR: #4210 PR 4300", "OLD PR: #4210 PR 4300 open 5 h (limit 4)"
m.escalate(1800000000, {k: pr}, {k: {"n": 2}}, {})
print(len(got), " ".join(a[3] for a in got))
P
}
rm -f "$T/s.db"; dl dl-ddddddd4 $((NOW-100)) "PR 4300"; card dl-ddddddd4 OPEN Queued
OUT=$(es); chk "escalate: owned PR alert files no item" '[ "${OUT%% *}" = 0 ]'
dl dl-eeeeeee5 $((NOW-9000)) "PR 4300 old"; card dl-ddddddd4 CLOSED Done
OUT=$(es); chk "escalate: uncarded owner still files, worded" '[ "${OUT%% *}" = 1 ] && grep -q "owner dl-eeeeeee5 has no card after 2 h" <<<"$OUT" && ! grep -q "has no card after 2 h has no card" <<<"$OUT"'
# urgent_tier(): uncarded owner -> worded urgent item (#4802)
ug() { python3 -I - "$S" <<'P'
import importlib.util as u, sys
sp = u.spec_from_file_location("co", sys.argv[1]); m = u.module_from_spec(sp); sp.loader.exec_module(m)
got = []
m.send = lambda a: (got.append(a) or (0, ""))
k, pr = "worker:OLD PR: #4210 PR 4300", "OLD PR: #4210 PR 4300 open 5 h (limit 4)"
m.urgent_tier(1800000000, True, {k: pr}, {k: {"n": 99}}, {}, "d1")
print(len(got), " ".join(a[3] for a in got))
P
}
OUT=$(ug); chk "urgent: uncarded owner worded" '[ "${OUT%% *}" = 1 ] && grep -q "Owner dl-eeeeeee5 has no card after 2 h" <<<"$OUT"'
# replay: 24 h of repeat alerts (every 10 min) file one item per key
rp() { python3 -I - "$S" <<'P'
import importlib.util as u, sys
sp = u.spec_from_file_location("co", sys.argv[1]); m = u.module_from_spec(sp); sp.loader.exec_module(m)
got = []
m.send = lambda a: (got.append(a) or (0, ""))
k, pr = "worker:OLD PR: #4210 PR 4300", "OLD PR: #4210 PR 4300 open 5 h (limit 4)"
for i in range(144):
    m.escalate(1800000000 + i * 600, {k: pr}, {k: {"n": 2 + i}}, {})
print(len(got))
P
}
rm -f "$T/state/delegate.jsonl" "$T/s.db"; dl dl-fffffff6 $((NOW-100)) "PR 4300"; card dl-fffffff6 OPEN Queued
OUT=$(rp); chk "replay 24 h, owned: 0 items" '[ "$OUT" = 0 ]'
# #4877: a bare "#4287" (a board card) is not PR 4287; the key naming the PR wins
rm -f "$T/state/delegate.jsonl" "$T/s.db"
dl dl-11111111 $((NOW-41*3600)) "fix board card #4287 closed"
dl dl-22222222 $((NOW-100)) "(part of #4814) PR 4287"; card dl-22222222 OPEN Queued
OUT=$(cv "worker:X" "OLD PR: #4814 PR 4287 open 41 h (limit 4)"); chk "card-number clash: PR key owns" 'grep -q "owner.*dl-22222222" <<<"$OUT"'
rm -f "$T/state/delegate.jsonl"; dl dl-11111111 $((NOW-41*3600)) "fix board card #4287 closed"
OUT=$(cv "worker:X" "OLD PR: #4814 PR 4287 open 41 h (limit 4)"); chk "bare #4287 alone is no owner" '[ "$OUT" = None ]'
# #4888 step 4: replay 15 alerts (fixture of the 09:25 CST set: 6 owned
# by a later carded key, 9 only uncarded) -> expect 6 owner, 9 nocard
rl() { python3 -I - "$S" "$D/modules/claude/office-watchdog/tests/replay-4888.json" "$T" <<'P2'
import importlib.util as u, json, sys
f = json.load(open(sys.argv[2])); st = sys.argv[3] + "/state"
with open(st + "/delegate.jsonl", "w") as o:
    o.write("".join(json.dumps(x) + "\n" for x in f["delegates"]))
json.dump({"items": f["cards"]}, open(sys.argv[3] + "/cards.json", "w"))
sp = u.spec_from_file_location("co", sys.argv[1]); m = u.module_from_spec(sp); sp.loader.exec_module(m)
n = {"owner": 0, "nocard": 0, "none": 0}; bad = []
for a in f["alerts"]:
    p = "OLD PR: #4802 PR %d open 5 h (limit 4)" % a["pr"]
    c = m.cover(f["now"], "worker:" + p, p, "watchdog: worker:" + p)
    g = c[0] if c else "none"; n[g] = n.get(g, 0) + 1
    if g != a["expect"]: bad.append(a["pr"])
print("owner=%d nocard=%d none=%d bad=%s" % (n["owner"], n["nocard"], n["none"], bad))
P2
}
rm -f "$T/state/delegate.jsonl" "$T/s.db"
OUT=$(rl); echo "  $OUT"; chk "replay 15 alerts: 6 owner, 9 nocard" '[ "$OUT" = "owner=6 nocard=9 none=0 bad=[]" ]'
exit $F
