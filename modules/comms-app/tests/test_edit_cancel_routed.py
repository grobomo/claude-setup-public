#!/usr/bin/env python3
"""test_edit_cancel_routed.py (#4248, part of #1728): EDIT: item-N and
CANCEL: item-N act only on a still-waiting item routed from this chat.
Unit tests on edit_cancel.py with a temp secretary DB. PASS/FAIL lines,
"failed N", exit 1 on any failure."""
import atexit, os, shutil, sqlite3, sys, tempfile
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import edit_cancel as ec
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


T = tempfile.mkdtemp(prefix="editcancel-")
atexit.register(shutil.rmtree, T, True)
DB = os.path.join(T, "s.db")
c = sqlite3.connect(DB)
c.execute("CREATE TABLE items (id INTEGER PRIMARY KEY, kind TEXT, title TEXT, body TEXT,"
          " status TEXT DEFAULT 'waiting', closed_at TEXT, note TEXT)")
for i, st in ((1, "waiting"), (2, "given"), (3, "done"), (4, "waiting"), (5, "deferred"), (6, "taken")):
    c.execute("INSERT INTO items (id, kind, title, body, status) VALUES (?, 'chat', 't', 'old', ?)", (i, st))
c.commit()
OWN = [1, 2, 3, 5, 6]  # item 4 belongs to another chat
W = lambda t: "W[" + t + "]"


def row(i):
    return sqlite3.connect(DB).execute("SELECT status, body, note FROM items WHERE id=?", (i,)).fetchone()


def act(v, i, t=""):
    return ec.act(DB, OWN, v, i, t, W, "2026-12-30T00:00:00Z")


p = ec.parse("Done.\nEDIT: item-1 Title: New\nDetails: more\nPriority: P2\nCANCEL: item 2\nROUTE: new x")
check("parse finds both lines", [(v, i) for v, i, _ in p] == [("EDIT", 1), ("CANCEL", 2)], p)
check("edit text runs to next tag", p[0][2] == "Title: New\nDetails: more\nPriority: P2", p)
check("strip removes tags and edit text",
      ec.strip("Hi\nEDIT: item-1 a\nmore\nROUTE: new x") == "Hi\nROUTE: new x")

r = act("EDIT", 1, "Title: New")
check("edit replaces body", row(1)[1] == "W[Title: New]" and "updated" in r, (row(1), r))
check("edit keeps waiting", row(1)[0] == "waiting")
r = act("CANCEL", 1)
check("cancel defers with note", row(1)[0] == "deferred" and "cancelled" in row(1)[2], row(1))

r = act("EDIT", 2, "x")
check("refuse given item", row(2) == ("given", "old", None) and "manager already has it" in r, (row(2), r))
r = act("CANCEL", 6)
check("refuse taken item", row(6)[0] == "taken" and "manager already has it" in r, (row(6), r))
r = act("CANCEL", 3)
check("refuse closed item", row(3)[0] == "done" and "already closed" in r, (row(3), r))
r = act("CANCEL", 5)
check("refuse deferred item", "already closed" in r, r)
r = act("EDIT", 4, "x")
check("refuse other chat", row(4)[1] == "old" and "not routed from this chat" in r, (row(4), r))
r = act("CANCEL", 4)
check("refuse cancel other chat", row(4)[0] == "waiting", row(4))
r = act("EDIT", 99, "x")
check("unknown id refused", "not routed" in r, r)
c.execute("INSERT INTO items (id, kind, body) VALUES (7, 'chat', 'old')")
c.commit()
OWN.append(7)
r = act("EDIT", 7, "")
check("empty edit refused", row(7)[1] == "old" and "no new text" in r, (row(7), r))
r = ec.act(os.path.join(T, "nodir", "x.db"), OWN, "CANCEL", 7, "", W, "z")
check("db error is a reply, not a crash", "database error" in r, r)
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
check("server calls edit_cancel.act", "edit_cancel.act(" in src and "edit_cancel.strip(" in src)
check("prompt names EDIT: and CANCEL:", "EDIT: item-N" in src and "CANCEL: item-N" in src)
print("failed", len(fails))
sys.exit(1 if fails else 0)
