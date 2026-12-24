#!/bin/bash
# Tests for tools/secretary with several repos: separation, new-repo
# discovery, migration of a v1 (one-repo) queue. Fake gh, no network.
# shellcheck disable=SC2016,SC2034
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import json, os, sys
p = os.environ["FAKE"]; st = json.load(open(p))
a = sys.argv[1:]
path = [x for x in a if x.startswith(("repos/", "user/"))][0]
if "-X" in a:
    body = [x for x in a if x.startswith("body=")][0][5:]
    st["posted"].append([path, body]); json.dump(st, open(p, "w")); print("{}"); sys.exit(0)
if path.startswith("user/repos"): print(json.dumps(st["user_repos"])); sys.exit(0)
if "--jq" in a:  # say's exists check (#910): every issue exists here
    print(path.rsplit("/", 1)[1]); sys.exit(0)
r = "/".join(path.split("/")[1:3]); d = st["repos"].get(r)
if d is None: print("404", file=sys.stderr); sys.exit(1)
import re
one = re.search(r"/issues/(\d+)$", path)
if one:  # single issue: found even when "hidden" from the list (race)
    m = [i for i in d["issues"] if i["number"] == int(one.group(1))]
    if not m: print("404", file=sys.stderr); sys.exit(1)
    print(json.dumps(m[0])); sys.exit(0)
L = (d["comments"] if "/issues/comments" in path else
     [i for i in d["issues"] if not i.get("hidden")])
print(json.dumps([L] if "--slurp" in a else L))  # slurp = list of pages
G
chmod +x "$T/gh"
mkdir -p "$T/home/.config/claude-setup"; echo "REPO=o/a" > "$T/home/.config/claude-setup/board.env"
printf '#!/bin/sh\necho "$*" >> "%s/board.log"\n' "$T" > "$T/board"; chmod +x "$T/board"
export HOME=$T/home GH=$T/gh FAKE=$T/fake.json SECRETARY_DB=$T/s.db BOARD_CMD=$T/board DISCOVER_MIN=0 PAIN_CMD=true
unset REPO
S="python3 -I $ROOT/tools/secretary"
C=$T/home/.config/claude-setup/repos.conf
cat > "$FAKE" <<'J'
{"repos": {"o/a": {"issues": [], "comments": []}, "o/b": {"issues": [], "comments": []}},
 "user_repos": [{"full_name": "o/old", "created_at": "2001-01-01T00:00:00Z"}], "posted": []}
J
edit() { python3 -c "import json,sys; p=sys.argv[1]; s=json.load(open(p)); exec(sys.argv[2]); json.dump(s,open(p,'w'))" "$FAKE" "$1"; }
com() { edit "s['repos']['$1']['comments'].append({'id': $2, 'issue_url': 'https://x/repos/$1/issues/$3', 'body': '$4', 'created_at': '2099-01-01T00:00:00Z', 'user': {'type': 'User'}, 'author_association': 'OWNER'})"; }

out=$($S collect); rc=$?
check "1 no repos.conf: made from board.env (board repo + its folder)" '[ $rc -eq 0 ] && grep -q "^o/a  /" "$C"'
check "1b first collect: baselines, nothing queued" '[[ "$out" == *"o/a: baseline set"* && "$out" == *"repo discovery: baseline set"* ]] && [ "$($S next)" = "nothing waiting" ]'
echo "o/b  /work/b" >> "$C"
$S collect >/dev/null
com o/a 11 5 "question for project A"
com o/b 12 5 "question for project B"
out=$($S collect)
check "2 same issue number in two repos: two items" '[[ "$out" == *"o/a: queued 1: #5 comment"* && "$out" == *"o/b: queued 1: #5 comment"* ]]'
check "2b board touched only for the board repo" '[ "$(grep -c . "$T/board.log")" = 1 ]'
export CLAUDE_STATUS_NAME=t1; TK=$T/status/t1.task
STATE_DIR=$T python3 -I "$ROOT"/modules/claude/continuous-work/record-claude-status.py --task "#9 main"
out=$($S next)
check "3 board (comms) repo item without project label: ask, never guess" '[[ "$out" == "ITEM 1"*"o/a#5 comment"*"PROJECT unknown"*"ask the user"*"project A"* ]] && [[ "$out" != *"folder: /"* ]]'
$S "done" 1 "answer A" >/dev/null
out=$($S next)
check "3b next item: other repo, its own folder" '[[ "$out" == *"o/b#5"*"folder: /work/b"*"project B"* ]]'
check "3c off-board item: task line untouched (#132)" 'grep -q "\"#9 main\"" "$TK"'
$S "done" 2 "answer B" >/dev/null; $S relay >/dev/null
check "4 each reply posted to its own repo" 'python3 -c "import json,sys; p=json.load(open(sys.argv[1]))[\"posted\"]; sys.exit(0 if [x[0] for x in p]==[\"repos/o/a/issues/5/comments\",\"repos/o/b/issues/5/comments\"] and \"answer A\" in p[0][1] and \"answer B\" in p[1][1] else 1)" "$FAKE"'
# Real-looking past dates: baseline 2020, repo 2021, its issue 2022 (all
# before "now", so starting the new repo at "now" would lose the issue).
python3 -c "import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute(\"update meta set v='2020-01-01T00:00:00Z' where k='discover_since'\"); c.commit()" "$SECRETARY_DB"
edit "s['user_repos'].append({'full_name': 'o/c', 'created_at': '2021-01-01T00:00:00Z'}); s['repos']['o/c']={'issues':[{'id': 99, 'number': 1, 'title': 'first', 'body': 'hello C', 'created_at': '2022-01-02T00:00:00Z', 'labels': [], 'user': {'type': 'User'}, 'author_association': 'OWNER'}], 'comments': []}"
out=$($S collect)
check "5 new repo found once, watched with folder -" '[[ "$out" == *"repo discovery: 1 new: o/c"* ]] && grep -q "^o/c  -$" "$C"'
check "5b old repo (before baseline) not added" '! grep -q "o/old" "$C"'
out=$($S next)
check "5c new-repo item: ask the user, no folder" '[[ "$out" == *"o/c new-repo"*"none yet (ask the user)"*"never mix projects"* ]]'
$S "done" 3 >/dev/null
out=$($S collect)
check "6 new repo: issue made before discovery is not lost" '[[ "$out" == *"o/c: queued 1: #1 new issue"* ]]'
out=$($S collect)
check "6b discovery does not repeat" '[[ "$out" != *"o/c"*"new: o/c"* ]] && [ "$(grep -c "^o/c" "$C")" = 1 ]'

# Migration: a v1 queue (no repo column, one 'since').
M=$T/v1.db
python3 - "$M" <<'P'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.executescript("""CREATE TABLE meta(k TEXT PRIMARY KEY, v TEXT);
CREATE TABLE items(id INTEGER PRIMARY KEY, gh_key TEXT UNIQUE, kind TEXT, issue INTEGER, title TEXT, body TEXT, created TEXT, status TEXT DEFAULT 'waiting', given_at TEXT, closed_at TEXT, note TEXT);
CREATE TABLE outbox(id INTEGER PRIMARY KEY, item INTEGER, issue INTEGER, body TEXT, created TEXT, tries INTEGER DEFAULT 0, last_error TEXT, sent_at TEXT);
INSERT INTO meta VALUES('since','2099-01-01T00:00:00Z');
INSERT INTO items(gh_key,kind,issue,title,body,created) VALUES('comment:1','comment',7,'t','old item','2099-01-01T00:00:00Z');""")
c.commit()
P
out=$(SECRETARY_DB=$M $S next)
check "7 v1 queue: old item kept, given the board repo" '[[ "$out" == "ITEM 1"*"o/a#7 comment"*"old item"* ]]'
check "7b v1 since mark moved to since:o/a" 'python3 -c "import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); sys.exit(0 if c.execute(\"select v from meta where k=?\",(\"since:o/a\",)).fetchone() and not c.execute(\"select 1 from meta where k=?\",(\"since\",)).fetchone() else 1)" "$M"'
# project:NAME labels on the board (comms) repo pick the project folder.
iss() { edit "s['repos']['$1']['issues'].append({'id': 500+$2, 'number': $2, 'title': 't$2', 'body': 'b', 'created_at': '2000-01-01T00:00:00Z', 'labels': [{'name': n} for n in '$3'.split()], 'user': {'type': 'User'}, 'author_association': 'OWNER'})"; }
iss o/a 7 "project:b P1"; iss o/a 9 ""; iss o/a 11 "project:zzz"; iss o/b 12 "project:a"
com o/a 31 7 "work on B please"; com o/a 32 9 "no label here"; com o/a 33 11 "unknown project"; com o/b 34 12 "label in a code repo"
$S collect >/dev/null
# nx REF: close items until the one for REF (e.g. o/a#7) is shown; its text stays in $out.
nx() { for _ in 1 2 3 4 5 6 7 8; do out=$($S next); id=$(echo "$out" | sed -n 's/^ITEM \([0-9]*\).*/\1/p'); [ -n "$id" ] || return; $S "done" "$id" >/dev/null; [[ "$out" == *" $1 "* ]] && return; done; }
nx o/a#7; check "6a label project:b: work in o/b's folder, reply to o/a" '[[ "$out" == *"o/a#7"*"PROJECT o/b  folder: /work/b"*"reply goes to o/a"* ]]'
nx o/a#9; check "6b no label: ask the user, never guess" '[[ "$out" == *"o/a#9"*"PROJECT unknown"*"ask the user"* ]]'
nx o/a#11; check "6c label for a project not in repos.conf: ask" '[[ "$out" == *"o/a#11"*"project:zzz"*"not in repos.conf"*"ask the user"* ]]'
nx o/b#12; check "6d code repo item: its own repo and folder (label ignored)" '[[ "$out" == *"o/b#12"*"PROJECT o/b  folder: /work/b"* ]]'
# A repo marked `default` in repos.conf takes unlabeled board issues
# (user, item 261). Break test: two defaults -> ask again.
iss o/a 15 ""; com o/a 36 15 "unlabeled, default set"
sed -i 's#^\(o/b  [^ ]*\)$#\1  default#' "$C"
$S collect >/dev/null
nx o/a#15; check "6f no label + default mark: default's folder" '[[ "$out" == *"o/a#15"*"PROJECT o/b  folder: /work/b"* ]]'
iss o/a 16 ""; com o/a 37 16 "two defaults"
sed -i 's#^\(o/a  [^ ]*\)$#\1  default#' "$C"
$S collect >/dev/null
nx o/a#16; check "6g two defaults: ask, never guess" '[[ "$out" == *"o/a#16"*"PROJECT unknown"* ]]'
sed -i 's#  default$##' "$C"
# Race (seen 2026-12-08, item 33): a comment lands after collect listed the
# updated issues, so its issue is not in that list. It must still get the
# issue's title and project label (one extra lookup), not "PROJECT unknown".
iss o/a 13 "project:b P1"; edit "s['repos']['o/a']['issues'][-1]['hidden'] = True"
com o/a 35 13 "comment during the race"
$S collect >/dev/null
nx o/a#13; check "6e comment on an issue missing from the list: title + project looked up" '[[ "$out" == *"o/a#13 comment -- t13"*"PROJECT o/b  folder: /work/b"* ]] && [[ "$out" == "ITEM"*"P1"* ]]'
# #761: a bare #N means the board repo (o/a). When #N's only item is in
# another watched repo, say refuses and names the full form.
com o/b 40 77 "question only in project B"
$S collect >/dev/null
out=$($S say '#77' 'reply meant for B' 2>&1); rc=$?
check "8 bare #N, item only in another repo: refused with the full-form hint" '[ $rc -eq 2 ] && [[ "$out" == *"#77 is ambiguous"*"Did you mean o/b#77?"* ]]'
out=$(PII_DENYLIST=unused-word $S say 'o/b#77' 'reply meant for B' 2>&1); rc=$?
check "8b the full form is accepted (confirmation names the repo)" '[ $rc -eq 0 ] && [[ "$out" == "reply to o/b#77 queued for GitHub" ]]'
out=$($S say '#5' 'reply for A' 2>&1); rc=$?
check "8c bare #N with an item in the board repo too: no hint" '[ $rc -eq 0 ] && [[ "$out" == "reply to o/a#5 queued for GitHub" ]]'
out=$($S say '#78' 'note on a fresh board issue' 2>&1); rc=$?
check "8d bare #N with no item anywhere: no hint" '[ $rc -eq 0 ] && [[ "$out" == "reply to o/a#78 queued for GitHub" ]]'
# an item left from a repo no longer in repos.conf is no hint
python3 -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute("INSERT INTO items(gh_key,kind,issue,title,body,created,status,repo) VALUES(?,?,?,?,?,?,?,?)", ("gone-79","comment",79,"t","b","2099-01-01T00:00:00Z","done","o/gone")); c.commit()' "$SECRETARY_DB"
out=$($S say '#79' 'note for A' 2>&1); rc=$?
check "8e bare #N, item only in an unwatched repo: no hint" '[ $rc -eq 0 ] && [[ "$out" == "reply to o/a#79 queued for GitHub" ]]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
