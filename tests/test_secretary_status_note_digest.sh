#!/bin/bash
# #3940: a pure worker status note closes at intake and shows in the
# digest; a question, the user's words and a send-back do not. No network.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import json, os, sys
st = json.load(open(os.environ["FAKE"]))
path = sys.argv[2]
if "/issues/comments" in path:
    print(json.dumps([st["comments"]] if "--slurp" in sys.argv else st["comments"]))
elif "/issues?" in path: print("[[]]" if "--slurp" in sys.argv else "[]")
else: sys.exit(1)
G
chmod +x "$T/gh"
printf '#!/bin/sh\necho "$*" >> "%s/board.log"\n' "$T" > "$T/board"; chmod +x "$T/board"
export GH=$T/gh FAKE=$T/fake.json REPO=o/r SECRETARY_DB=$T/s.db BOARD_CMD=$T/board
S="python3 -I $ROOT/tools/secretary"
echo '{"comments":[]}' > "$FAKE"
com() { python3 - "$FAKE" "$@" <<'P'
import json, sys
p, i, n, login, assoc, b = sys.argv[1:7]; s = json.load(open(p))
s["comments"].append({"id": int(i), "issue_url": "https://x/repos/o/r/issues/" + n, "body": b,
  "html_url": "https://x/c/" + i, "created_at": "2099-01-01T00:00:00Z",
  "user": {"type": "User", "login": login}, "author_association": assoc, "reactions": {}})
json.dump(s, open(p, "w"))
P
}
$S collect >/dev/null   # baseline
com 1 7 owner OWNER $'Done: PR #7.\n<!-- worker-note -->'
com 2 8 owner OWNER $'Blocked, which option do you want?\n<!-- worker-note -->'
com 3 9 owner OWNER "Done: PR #7."   # same text, no marker: a user comment
com 4 10 claude3 CONTRIBUTOR $'Manager: changes on abcdef1.\n\nfix it\n<!-- manager: changes -->'
out=$($S collect)
check "1 question note and unmarked comment queue" '[[ "$out" == "queued 2: #8 comment, #9 comment"* ]]'
out=$($S status-digest)
check "2 digest lists the pure note only" '[[ "$out" == *": 1"* && "$out" == *"o/r#7"* && "$out" != *"#8"* && "$out" != *"#9"* && "$out" != *"#10"* ]]'
out=$(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT count(*) FROM items WHERE status=\"waiting\"").fetchone()[0])' "$SECRETARY_DB")
check "3 both wait" '[ "$out" = 2 ]'
check "4 no board move for the closed note" '! grep -qx "answered 7" $T/board.log'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
