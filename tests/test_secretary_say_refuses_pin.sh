#!/bin/bash
# dl-308ff39a (#1728): secretary say refuses pin/pinned/unpin
# in own prose; quoted evidence passes.
# Fake gh, no network.
# shellcheck disable=SC2016,SC2034
. "$(dirname "$0")/lib/hermetic-header.sh"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import os, sys
a = sys.argv[1:]
path = ([x for x in a if x.startswith("repos/")] or [""])[0]
# #910: issues listed in GONE answer 404 (GET and POST); NET fails GETs
if any(path.startswith(g + "/") or path == g for g in os.environ.get("GONE", "").split()):
    sys.stderr.write("gh: Not Found (HTTP 404)\n"); sys.exit(1)
# #1018: REDIRECT="old/name=new/name ..." answers GET repos/old/name
# with the new full_name, like GitHub's rename redirect; other bare
# repo GETs answer their own name. GH_LOG records every call.
if os.environ.get("GH_LOG"):
    open(os.environ["GH_LOG"], "a").write(" ".join(a) + "\n")
if path.count("/") == 2 and "POST" not in a and not os.environ.get("NET"):
    m = dict(x.split("=", 1) for x in os.environ.get("REDIRECT", "").split())
    print(m.get(path[6:], path[6:])); sys.exit(0)
if os.environ.get("NET") and "POST" not in a:
    sys.stderr.write("read tcp: connection reset by peer\n"); sys.exit(1)
if "POST" in a:
    path = [x for x in a if x.startswith("repos/")][0]
    body = [x for x in a if x.startswith("body=")][0][5:]
    with open(os.environ["POSTS"], "a") as f:
        f.write(path + " " + body.replace("\n", "|") + "\n")
    print("{}"); sys.exit(0)
c = os.environ.get("COMMENTS")
if c and os.path.exists(c) and any("/comments" in x for x in a):
    print(open(c).read()); sys.exit(0)
print("[]")
G
chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh POSTS=$T/posts REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' BOARD_CMD=
touch "$POSTS"
S="python3 -I $ROOT/tools/secretary"
rows() { python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); print(c.execute("SELECT count(*) FROM outbox WHERE issue=? AND repo=?",(int(sys.argv[2]),sys.argv[3])).fetchone()[0])' "$SECRETARY_DB" "$1" "$2"; }
H="assign"
out=$($S say '#9' "the worker is pinned to 1199" 2>&1); rc=$?
check "pinned in prose is refused (exit 2)" '[ $rc -eq 2 ]'
check "hint names assign and dl-308ff39a" 'echo "$out" | grep -q "say .$H.*dl-308ff39a"'
out=$($S say '#9' "Unpin it now" 2>&1); rc=$?
check "Unpin, any case, is refused" '[ $rc -eq 2 ]'
out=$($S say '#9' "the worker is assigned to 1199" 2>&1); rc=$?
check "assigned passes" '[ $rc -eq 0 ]'
out=$($S say '#9' "$(printf 'see:\n> pinned to 1199')" 2>&1); rc=$?
check "a quoted > line passes" '[ $rc -eq 0 ]'
out=$($S say '#9' 'the `pin` command is gone' 2>&1); rc=$?
check "backticked pin passes" '[ $rc -eq 0 ]'
out=$($S say '#9' 'you wrote "pin it" earlier' 2>&1); rc=$?
check "double-quoted pin passes" '[ $rc -eq 0 ]'
out=$($S say '#9' "label pin-sha-3 stays" 2>&1); rc=$?
check "hyphenated pin-sha-N passes" '[ $rc -eq 0 ]'
# #4275: tool posts (--as service) quote card titles: not checked
TT="#3822 SearXNG: pinned rootless run"
out=$($S say --no-ask --as "L4 service" '#9' "$TT" 2>&1); rc=$?
check "--as L4 service with pinned title passes" '[ $rc -eq 0 ]'
out=$($S say --no-ask '#9' "$TT" 2>&1); rc=$?
check "same title, default speaker, refused" '[ $rc -eq 2 ]'
# done with a reply: close() runs the same check (dl-308ff39a)
mk() { python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); cur=c.execute("INSERT INTO items(gh_key,kind,issue,title,body,created,repo) VALUES(?,?,?,?,?,?,?)",(sys.argv[2],"comment",9,"t","b","2026-01-01T00:00:00Z","o/r")); c.commit(); print(cur.lastrowid)' "$SECRETARY_DB" "$1"; }
st() { python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT status FROM items WHERE id=?",(int(sys.argv[2]),)).fetchone()[0])' "$SECRETARY_DB" "$1"; }
i=$(mk d1)
out=$($S "done" "$i" "the worker is pinned to 1199" 2>&1); rc=$?
check "done: pinned in reply is refused (exit 2)" '[ $rc -eq 2 ]'
check "done: refused item stays open" '[ "$(st "$i")" != done ]'
i=$(mk d2)
out=$($S "done" "$i" "$(printf 'see:\n> pinned to 1199')" 2>&1); rc=$?
check "done: a quoted > line passes" '[ $rc -eq 0 ] && [ "$(st "$i")" = done ]'
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
