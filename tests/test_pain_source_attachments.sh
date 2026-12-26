#!/bin/bash
# #3141 (part of #1728): tools/list-inbound-attachments and the
# unread-attachment producer on a fixture. Temp dir only.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
T=$root/tools/list-inbound-attachments P=$root/modules/pain/producers/unread-attachment
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
fails=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails+1)); }
export SECRETARY_DB=$t/no.db  # never the real DB
s=$t/s; mkdir -p "$s"
echo '{"id": "m1", "ts": 100, "attachments": ["a.pdf", "b.png"]}' >"$s/inbound-attachments.jsonl"
echo 'junk' >>"$s/inbound-attachments.jsonl"
echo '{"message": "m1", "attachment": "a.pdf"}' >"$s/opened-attachments.jsonl"
out=$(PAIN_STATE_DIR=$s "$T"); rc=$?
[ $rc = 0 ] && ok "tool rc 0" || bad "tool rc $rc"
echo "$out" | python3 -c 'import json,sys;d=json.load(sys.stdin);assert len(d["messages"])==1 and d["opened"][0]["attachment"]=="a.pdf"' && ok "tool lists both" || bad "tool json: $out"
out=$(PAIN_STATE_DIR=$s "$P"); rc=$?
[ $rc = 0 ] && ok "producer default rc 0" || bad "producer rc $rc"
echo "$out" | python3 -c 'import json,sys;d=json.load(sys.stdin);assert d["messages"] and d["opened"] and d["hours"]==24' && ok "producer output" || bad "producer json: $out"
out=$(PAIN_STATE_DIR=$s PAIN_ATTACHMENTS_CMD="$T" "$P"); [ $? = 0 ] && ok "producer with CMD" || bad "producer CMD"
PAIN_STATE_DIR=$t/none "$T" 2>/dev/null; [ $? = 3 ] && ok "no files exit 3" || bad "no files rc"
PAIN_STATE_DIR=$t/none "$P" 2>/dev/null; [ $? = 3 ] && ok "producer no source exit 3" || bad "producer no source"
mkdir "$t/dir"
PAIN_INBOUND_FILE=$t/dir "$T" 2>/dev/null; [ $? = 1 ] && ok "failed read exit 1" || bad "failed read rc"
PAIN_INBOUND_FILE=$t/dir "$P" 2>/dev/null; [ $? = 1 ] && ok "producer failed read exit 1" || bad "producer failed read"
# #3148: screenshot items from a secretary DB (items columns of tools/secretary)
d=$t/d; mkdir "$d"; db=$d/secretary.db
python3 - "$db" <<'PY'
import sqlite3, sys, time
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, gh_key TEXT UNIQUE, kind TEXT, issue INTEGER, title TEXT, body TEXT, created TEXT, status TEXT DEFAULT 'waiting', given_at TEXT, closed_at TEXT, note TEXT, repo TEXT, prio INTEGER, due TEXT, project TEXT)")
L = "https://github.com/OWNER/NAME/blob/main/images/%s.png"
new = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 3600))
old = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 30 * 86400))
two = "see %s and %s" % (L % "x1", L % "x2")
for i, (cr, body, st, note) in enumerate([
        (new, two, "done", "ok\nSaw: a menu\nSaw: a list"),
        (new, two, "done", "Saw: only one"),
        (old, L % "o1", "waiting", None),
        (new, L % "m1", "done", "merged into item 1"),
        (new, "no image", "waiting", None)], 1):
    c.execute("INSERT INTO items(id, created, body, status, note) VALUES(?,?,?,?,?)", (i, cr, body, st, note))
c.commit()
PY
out=$(SECRETARY_DB=$db PAIN_STATE_DIR=$d "$T"); rc=$?
[ $rc = 0 ] && ok "db rc 0" || bad "db rc $rc"
chk() { echo "$out" | python3 -c "import json,sys;d=json.load(sys.stdin);m={x['id']:x for x in d['messages']};o=[(x['message'],x['attachment']) for x in d['opened']];assert $1" && ok "$2" || bad "$2: $out"; }
chk "m['secretary:1']['attachments']==['x1.png','x2.png'] and isinstance(m['secretary:1']['ts'],int)" "two links -> one message"
chk "o.count(('secretary:1','x1.png'))==1 and ('secretary:1','x2.png') in o" "two Saw: -> two opened"
chk "'secretary:2' in m and not [x for x in o if x[0]=='secretary:2']" "one Saw: -> no opened"
chk "'secretary:3' not in m" "old item -> no message"
chk "'secretary:4' not in m and 'secretary:5' not in m" "merged/no-image -> no message"
cp "$s/inbound-attachments.jsonl" "$d/"
out=$(SECRETARY_DB=$db PAIN_STATE_DIR=$d "$T")
chk "'m1' in m and 'secretary:1' in m" "db and file -> rows from both"
SECRETARY_DB=$db PAIN_STATE_DIR=$t/none "$T" >/dev/null; [ $? = 0 ] && ok "db only rc 0" || bad "db only rc"
echo junk >"$t/bad.db"
e=$(SECRETARY_DB=$t/bad.db PAIN_STATE_DIR=$t/none "$T" 2>&1 >/dev/null); rc=$?
[ $rc = 1 ] && [ "$(echo "$e" | wc -l)" = 1 ] && ok "bad db exit 1, one line" || bad "bad db rc $rc: $e"
[ $fails = 0 ] && { echo "PASS test_pain_source_attachments"; exit 0; }
echo "$fails failed"; exit 1
