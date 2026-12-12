#!/bin/bash
# shellcheck disable=SC2034  # vars are read inside check()'s eval strings
# Tests for the secretary's reaction collector (#105) with a fake gh.
# Plan: wiki/plans/secretary-reactions.md. No network.
# shellcheck disable=SC2016
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import json, os, sys
st = json.load(open(os.environ["FAKE"]))
path = sys.argv[2]
with open(os.environ["FAKE"] + ".calls", "a") as f:
    f.write(path.split("?")[0] + "\n")
if path.split("?")[0].endswith("/reactions"):
    cid = path.split("/")[5]
    print(json.dumps(st["rx"].get(cid, [])))
elif "/issues/comments" in path:
    L = st["comments"]  # slurp = list of pages
    print(json.dumps([L] if "--slurp" in sys.argv else L))
elif "/issues?" in path: print("[[]]" if "--slurp" in sys.argv else "[]")
else: sys.exit(1)
G
chmod +x "$T/gh"
printf '#!/bin/sh\necho "$*" >> "%s/board.log"\n' "$T" > "$T/board"; chmod +x "$T/board"
export GH=$T/gh FAKE=$T/fake.json REPO=o/r SECRETARY_DB=$T/s.db BOARD_CMD=$T/board
S="python3 -I $ROOT/tools/secretary"
echo '{"comments":[],"rx":{}}' > "$FAKE"
# com ID ISSUE BODY ; rx CID RID CONTENT LOGIN (also bumps the rollup)
com() { python3 - "$FAKE" "$@" <<'P'
import json, sys
p, i, n, b = sys.argv[1:5]; s = json.load(open(p))
s["comments"].append({"id": int(i), "issue_url": "https://x/repos/o/r/issues/" + n, "body": b,
  "html_url": "https://x/c/" + i, "created_at": "2099-01-01T00:00:00Z",
  "user": {"type": "User"}, "author_association": "OWNER", "reactions": {}})
json.dump(s, open(p, "w"))
P
}
rx() { python3 - "$FAKE" "$@" <<'P'
import json, sys
p, cid, rid, what, who = sys.argv[1:6]; s = json.load(open(p))
s["rx"].setdefault(cid, []).append({"id": int(rid), "content": what,
  "user": {"login": who}, "created_at": "2099-01-01T00:00:00Z"})
for m in s["comments"]:
    if str(m["id"]) == cid:
        m["reactions"][what] = m["reactions"].get(what, 0) + 1
json.dump(s, open(p, "w"))
P
}
ncalls() { grep -c '/reactions$' "$FAKE.calls" 2>/dev/null || echo 0; }

com 1 5 "[claude] old reply"
rx 1 901 -1 o
$S collect >/dev/null   # since baseline (comments)
out=$($S collect)
check "1 first reaction pass: baseline, old -1 not queued" '[ "$out" = "queued 0" ] && [ "$($S next)" = "nothing waiting" ]'

com 2 6 "[claude] Plan: do X"
com 3 6 "user comment, not mine"
rx 2 902 -1 o
rx 2 903 +1 o
rx 3 904 -1 o
rx 2 905 confused stranger
out=$($S collect)
check "2 new -1 and +1 on my comment: queued; -1 on user comment + stranger ignored" '[ "$out" = "queued 3: #6 comment, #6 reaction, #6 reaction" ]'
out=$($S next)
check "3 item is P1, names the reaction and the comment" '[[ "$out" == *"P1 o/r#6 reaction"* ]] && [[ "$out" == *"thumbs-down"* ]] && [[ "$out" == *"Plan: do X"* ]]'
check "4 card moved like an answered comment" 'grep -qx "answered 6" $T/board.log'
id=$(printf '%s\n' "$out" | sed -n 's/^ITEM \([0-9]*\).*/\1/p'); $S defer "$id" t >/dev/null

before=$(ncalls)
out=$($S collect)
check "5 nothing new: no item, no per-comment fetch" '[ "$out" = "queued 0" ] && [ "$(ncalls)" = "$before" ]'

rx 2 907 heart o
out=$($S collect)
check "6 heart: queued (#105 all emojis)" '[ "$out" = "queued 1: #6 reaction" ]'
out=$(python3 -c 'import sqlite3,sys; print("|".join(map(str, sqlite3.connect(sys.argv[1]).execute("SELECT prio, body FROM items WHERE gh_key=?", ("reaction:907",)).fetchone() or ())))' "$SECRETARY_DB")
check "6a heart item is P3, says no action" '[[ "$out" == 3\|*"heart"*"No action"* ]]'
rx 2 906 +1 o
out=$($S collect)
check "6b second +1: queued once" '[ "$out" = "queued 1: #6 reaction" ]'
out=$(python3 -c 'import sqlite3,sys; print("|".join(map(str, sqlite3.connect(sys.argv[1]).execute("SELECT prio, body FROM items WHERE gh_key=?", ("reaction:906",)).fetchone() or ())))' "$SECRETARY_DB")
check "6c +1 item is P3 and says go ahead" '[[ "$out" == 3\|*"thumbs-up"*"go ahead with the plan"* ]]'

rx 2 908 confused o
out=$($S collect)
n=$(python3 -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT count(*) FROM items WHERE kind=?", ("reaction",)).fetchone()[0])' "$SECRETARY_DB")
check "7 confused later: queued once, old -1 not again" '[ "$out" = "queued 1: #6 reaction" ] && [ "$n" = 5 ]'
q() { python3 -c 'import sqlite3,sys; print("|".join(map(str, sqlite3.connect(sys.argv[1]).execute("SELECT prio, body FROM items WHERE gh_key=?", (sys.argv[2],)).fetchone() or ())))' "$SECRETARY_DB" "$1"; }
out=$(q reaction:908)
check "7a confused (#105 recal): P1, asks what went wrong" '[[ "$out" == 1\|*"disappointed"*"what went wrong"* ]]'
rx 2 909 eyes o; rx 2 910 rocket o; $S collect >/dev/null
out=$(q reaction:909)
check "7b eyes: update at each step" '[[ "$out" == 3\|*"update on it at each step"* ]]'
out=$(q reaction:910)
check "7c rocket: exciting, no longer go-ahead" '[[ "$out" == *"exciting"*"No action"* ]] && [[ "$out" != *"go ahead"* ]]'

com 4 7 "[claude] Older reply"
rx 4 911 +1 o
rx 4 912 heart o
python3 -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("INSERT OR REPLACE INTO meta VALUES(?,?)", ("rx:4", "{\"-1\": 0, \"confused\": 0, \"+1\": 1}")); c.commit()' "$SECRETARY_DB"
out=$($S collect)
check "8 counts stored before #105: old heart not queued" '[ "$out" = "queued 0" ]'

echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
