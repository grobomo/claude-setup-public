#!/usr/bin/env python3
"""test_refusal_retry.py (#5121, part of #1728): a server refusal of a
receptionist EDIT/CANCEL/REMIND goes back to the receptionist once in
the same turn; the user never sees the raw "I did not ..." line.
Fake receptionist, real edit_cancel.py and reminders.py refusals.
PASS/FAIL lines, "failed N", exit 1 on any failure."""
import atexit, os, shutil, sqlite3, sys, tempfile
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import edit_cancel as ec
import refusal_retry as rr
import reminders
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


T = tempfile.mkdtemp(prefix="refusal-")
atexit.register(shutil.rmtree, T, True)
DB = os.path.join(T, "s.db")
c = sqlite3.connect(DB)
c.execute("CREATE TABLE items (id INTEGER PRIMARY KEY, kind TEXT, title TEXT, body TEXT,"
          " status TEXT DEFAULT 'waiting', closed_at TEXT, note TEXT)")
c.execute("INSERT INTO items (id, kind, title, body) VALUES (7, 'chat', 't', 'old')")
c.commit()
c.close()


def act(res):  # what the server does with one reply
    out = [ec.act(DB, [7], v, i, t, lambda x: x, "2027-01-02T00:00:00Z")
           for v, i, t in ec.parse(res)]
    return out + reminders.act(T, res, "sid")


def vis(t):
    return reminders.strip(ec.strip(t)).strip()


def fake(replies):  # fake receptionist: one reply per retry call
    notes = []

    def retry(note):
        notes.append(note)
        return replies.pop(0) if replies else None
    return retry, notes


def answer(ok, extra):
    return "\n".join(ok + ([extra] if extra else []))


# (a) empty EDIT: retried once, fixed, no raw line
r, notes = fake(["Updated it.\nEDIT: item-7\nTitle: New\nDetails: d\nPriority: P3"])
ok, extra, bad = rr.settle("Sure.\nEDIT: item-7", act, r, vis)
a = answer(ok, extra)
check("(a) one retry", len(notes) == 1, notes)
check("(a) note names the refusal", "the EDIT had no new text" in notes[0], notes)
check("(a) no 'I did not change' in answer", "I did not" not in a, a)
check("(a) the fix is done", "I updated item 7." in ok and
      sqlite3.connect(DB).execute("SELECT body FROM items WHERE id=7").fetchone()[0].startswith("Title: New"), ok)
check("(a) refusal kept for the log", bad == ["I did not change item 7: the EDIT had no new text."], bad)

# (b) refused twice: one plain sentence, no server line
r, notes = fake(["EDIT: item-7"])
ok, extra, bad = rr.settle("EDIT: item-7", act, r, vis)
a = answer(ok, extra)
check("(b) still one retry", len(notes) == 1, notes)
check("(b) one plain sentence", a == rr.FALLBACK, a)
check("(b) both refusals logged", len(bad) == 2, bad)
r, notes = fake(["I cannot change that one, sorry.\nEDIT: item-9 Title: x"])
ok, extra, bad = rr.settle("EDIT: item-9 Title: x", act, r, vis)
a = answer(ok, extra)
check("(b) receptionist's own sentence shown, no server line",
      a == "I cannot change that one, sorry." and "routed from this chat" not in a, a)
r, notes = fake([])  # retry turn failed (timeout)
ok, extra, bad = rr.settle("EDIT: item-7", act, r, vis)
check("(b) failed retry: plain sentence", answer(ok, extra) == rr.FALLBACK, extra)

# (c) success: unchanged, no retry
r, notes = fake(["never"])
ok, extra, bad = rr.settle("EDIT: item-7 Title: Again", act, r, vis)
check("(c) success: no retry", notes == [], notes)
check("(c) success line unchanged", ok == ["I updated item 7."] and extra == "" and bad == [], (ok, extra, bad))

# (d) REMIND refusal behaves like (a)
r, notes = fake(["REMIND: +4h check item 7"])
ok, extra, bad = rr.settle("REMIND: +99999d x\nREMIND-DONE: r42", act, r, vis)
a = answer(ok, extra)
check("(d) one retry naming both refusals", len(notes) == 1 and "r42" in notes[0], notes)
check("(d) no raw line in answer", "I did not" not in a, a)
check("(d) the fixed reminder is set", any(x.startswith("Reminder r") for x in ok), ok)
print("failed", len(fails))
sys.exit(1 if fails else 0)
