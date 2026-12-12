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
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
