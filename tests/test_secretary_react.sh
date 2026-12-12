#!/bin/bash
# Tests for `secretary react` (#195): Claude reacts to the user's
# comment. Fake gh records POSTs; no network.
# shellcheck disable=SC2016,SC2034  # vars are read inside eval
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import os, sys
a = sys.argv[1:]
if "POST" in a:
    path = [x for x in a if x.startswith("repos/")][0]
    f = [x for x in a if "=" in x][0]
    with open(os.environ["POSTS"], "a") as o:
        o.write(path + " " + f + "\n")
    if os.environ.get("FAIL"):
        print("HTTP 403", file=sys.stderr); sys.exit(1)
    print("{}"); sys.exit(0)
print("[]")
G
chmod +x "$T/gh"
export GH=$T/gh POSTS=$T/posts REPO=o/r SECRETARY_DB=$T/s.db BOARD_CMD=
touch "$POSTS"
S="python3 -I $ROOT/tools/secretary"
$S status >/dev/null 2>&1  # creates the db
python3 -I - "$SECRETARY_DB" <<'P'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
for i, k, n, r in [(1, "comment:111", 5, "x/y"),
                   (2, "edit:comment:222:2026-12-12T03:22:18Z", 6, None),
                   (3, "issue:999", 7, None),
                   (4, "edit:issue:999:abc:2026-12-12T03:22:18Z", 8, None),
                   (5, "local:x", 0, None),
                   (6, "reaction:5", 9, None)]:
    c.execute("INSERT INTO items(id,gh_key,kind,issue,repo,body) VALUES(?,?,?,?,?,'hi')",
              (i, k, k.split(":")[0], n, r))
c.commit()
P
last() { tail -1 "$POSTS"; }
out=$($S react 1 +1 2>&1)
check "comment: POST to its comment, own repo" '[ "$(last)" = "repos/x/y/issues/comments/111/reactions content=+1" ]'
out=$($S react 2 hooray 2>&1)
check "edited comment: same comment id" '[ "$(last)" = "repos/o/r/issues/comments/222/reactions content=hooray" ]'
out=$($S react 3 heart 2>&1)
check "issue: POST to the issue number" '[ "$(last)" = "repos/o/r/issues/7/reactions content=heart" ]'
out=$($S react 4 eyes 2>&1)
check "edited issue: the issue number" '[ "$(last)" = "repos/o/r/issues/8/reactions content=eyes" ]'
n=$(wc -l < "$POSTS")
out=$($S react 1 thumbsup 2>&1); rc=$?
check "unknown emoji: exit 2, lists names" '[ $rc -eq 2 ] && echo "$out" | grep -q rocket'
out=$($S react 5 +1 2>&1); rc=$?
check "local item: exit 1" '[ $rc -eq 1 ]'
out=$($S react 6 +1 2>&1); rc=$?
check "reaction item: exit 1" '[ $rc -eq 1 ]'
out=$($S react 77 +1 2>&1); rc=$?
check "missing item: exit 1" '[ $rc -eq 1 ]'
check "no POST for refused calls" '[ "$(wc -l < "$POSTS")" = "$n" ]'
out=$(FAIL=1 $S react 1 +1 2>&1); rc=$?
check "gh error: exit 1, shown" '[ $rc -eq 1 ] && echo "$out" | grep -q 403'
out=$($S next 2>&1)
check "next: the hint names react for a comment item" 'echo "$out" | grep -q "secretary react 1 "'
python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("UPDATE items SET status=\"done\" WHERE id<5"); c.commit()' "$SECRETARY_DB"
out=$($S next 2>&1)
check "next: no react hint for a local item" 'echo "$out" | grep -q "ITEM 5" && ! echo "$out" | grep -q "secretary react"'
# done --react (RCA 0011): react, then close; unknown flags refused
python3 -I - "$SECRETARY_DB" <<'P'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
for i, k in [(7, "comment:333"), (8, "comment:444"), (9, "comment:555")]:
    c.execute("INSERT INTO items(id,gh_key,kind,issue,repo,body) VALUES(?,?,'comment',10,NULL,'hi')", (i, k))
c.commit()
P
q() { python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone()[0])' "$SECRETARY_DB" "$1"; }
st() { q "SELECT status FROM items WHERE id=$1"; }
ob() { q "SELECT count(*) FROM outbox WHERE body LIKE '%$1%'"; }
out=$($S "done" 7 --react +1 Thanks a lot 2>&1); rc=$?
check "DR1 done --react: POST, closed, reply without flag" '[ $rc -eq 0 ] && [ "$(last)" = "repos/o/r/issues/comments/333/reactions content=+1" ] && [ "$(st 7)" = done ] && [ "$(ob "Thanks a lot")" = 1 ] && [ "$(ob --react)" = 0 ]'
n=$(wc -l < "$POSTS")
out=$($S "done" 8 --react thumbsup hi 2>&1); rc=$?
check "DR2 bad emoji: exit 2, no POST, item open" '[ $rc -eq 2 ] && [ "$(wc -l < "$POSTS")" = "$n" ] && [ "$(st 8)" != done ]'
out=$($S "done" 8 --reakt +1 hi 2>&1); rc=$?
check "DR3 unknown flag: exit 2, open, nothing queued" '[ $rc -eq 2 ] && echo "$out" | grep -q "unknown flag --reakt" && [ "$(st 8)" != done ] && [ "$(ob reakt)" = 0 ]'
out=$($S defer 8 -x why 2>&1); rc=$?
check "DR4 defer refuses flags too" '[ $rc -eq 2 ] && [ "$(st 8)" != done ]'
out=$(FAIL=1 $S "done" 8 --react +1 hi 2>&1); rc=$?
check "DR5 gh fails: exit 1, item stays open" '[ $rc -eq 1 ] && [ "$(st 8)" != done ]'
out=$($S "done" 8 "- step one" 2>&1); rc=$?
check "DR6 reply starting with a dash is text" '[ $rc -eq 0 ] && [ "$(ob "- step one")" = 1 ]'
printf 'from file\n' > "$T/r.txt"
out=$($S "done" 9 --react heart -F "$T/r.txt" 2>&1); rc=$?
check "DR7 --react with -F" '[ $rc -eq 0 ] && [ "$(last)" = "repos/o/r/issues/comments/555/reactions content=heart" ] && [ "$(ob "from file")" = 1 ]'
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
