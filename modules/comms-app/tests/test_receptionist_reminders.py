#!/usr/bin/env python3
"""test_receptionist_reminders.py (#4867, dl-872947ba): a REMIND line
from one run is stored by the server (notes chain) and listed as DUE in
a later run's recent.md, with a fresh module load (fresh session); a
request routed from another chat shows under 'Open requests from all
chats'. Run: python3 -I test_receptionist_reminders.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure."""
import atexit, importlib.util, json, os, shutil, sqlite3, sys, tempfile, time

d = tempfile.mkdtemp(prefix="remind-")
atexit.register(shutil.rmtree, d, True)
H = os.path.dirname(os.path.abspath(__file__))
fails = 0


def check(name, ok, got=None):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    fails += 0 if ok else 1


def load():
    """A fresh server module: nothing carried over in memory."""
    for m in ("reminders", "notes_chain"):
        sys.modules.pop(m, None)
    sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
    a = importlib.util.module_from_spec(sp)
    sp.loader.exec_module(a)
    a.STATE, a.SEC_DB = d, os.path.join(d, "s.db")
    a.RECEPTION, a.WIKI_MD = os.path.join(d, "rec"), os.path.join(d, "w")
    os.makedirs(a.RECEPTION, exist_ok=True)
    os.makedirs(a.WIKI_MD, exist_ok=True)
    return a


c = sqlite3.connect(os.path.join(d, "s.db"))
c.execute("CREATE TABLE items (id INTEGER PRIMARY KEY, kind TEXT, title TEXT, body TEXT,"
          " status TEXT, note TEXT, created TEXT)")
old = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - 5 * 3600))
c.execute("INSERT INTO items VALUES (11, 'chat', 'OWNREQ', '', 'waiting', '', ?)", (old,))
c.execute("INSERT INTO items VALUES (12, 'chat', 'OTHERREQ', '', 'given', '', ?)", (old,))
c.execute("INSERT INTO items VALUES (13, 'chat', 'CLOSEDREQ', '', 'done', 'no', ?)", (old,))
c.commit()
c.close()
SA, SB = "a" * 36, "b" * 36
json.dump({SA: {"items": [11]}, SB: {"items": [12, 13]}}, open(os.path.join(d, "chat-watch.json"), "w"))

# Run 1 (chat A): the receptionist's reply sets two reminders.
app = load()
rm = app.reminders
app.notes_chain.add(d, "a sticky note", "", SA)
n0 = app.notes_chain.notes(d)[0]["last"]
reply = ("Sure, I will check.\nREMIND: +1m follow up URGENTX item 11\n"
         "REMIND: +3d later LATERY\nREMIND: tomorrow bad\nDone.")
said = rm.act(d, reply, SA)
check("two set, bad time ignored", len(said) == 2 and all("set for" in s for s in said), said)
check("tags stripped from the reply", rm.strip(reply) == "Sure, I will check.\nDone.", rm.strip(reply))
check("secret refused", "did not set" in rm.act(d, "REMIND: +1h " + "tok" + "en=" + "ab12" * 3, SA)[0])

# Run 2, later, fresh module, chat B: the due reminder is listed first.
app = load()
real = time.time
time.time = lambda: real() + 120
try:
    app.refresh_reception("", SB)
finally:
    time.time = real
r = open(os.path.join(app.RECEPTION, "recent.md")).read()
sec = r.split("Your reminders", 1)[-1].split("Open requests", 1)[0]
check("due reminder listed in later run", "r1 DUE since" in sec and "URGENTX" in sec, sec)
check("not-due reminder listed as due later", "r2 due " in sec and "LATERY" in sec, sec)
pend = r.split("Open requests from all chats", 1)[-1]
check("other chat's request in pending list", "OWNREQ" in pend and "OTHERREQ" in pend, pend)
check("pending shows age", "5 h old" in pend, pend)
check("closed request left out", "CLOSEDREQ" not in pend, pend)
check("prompt teaches REMIND", "REMIND:" in app.RECEPTION_PROMPT)

# Clear, then the list is empty; sticky notes UI is not touched.
check("clear r1", app.reminders.act(d, "REMIND-DONE: r1", SB) == ["Reminder r1 cleared."])
check("clear unknown refused", "did not clear" in app.reminders.act(d, "REMIND-DONE: r9")[0])
ids = [x["id"] for x in app.reminders.open_reminders(d)]
check("only r2 left", ids == [2], ids)
ns = app.notes_chain.notes(d)
check("sticky note untouched by reminders", len(ns) == 1 and ns[0]["last"] == n0, ns)
print("failed", fails)
sys.exit(1 if fails else 0)
