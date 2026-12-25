#!/usr/bin/env python3
"""test_digest_recent.py: recent.md holds the latest digest posts (#2861).

Fake state file and secretary.db with 3 comments: the newest 2 show
under 'Latest digest'; a missing file gives '(no digest issue)'.
Run: python3 -I test_digest_recent.py   Prints PASS/FAIL and "failed N".
"""
import atexit, shutil, importlib.util, os, sqlite3, sys, tempfile

d = tempfile.mkdtemp()
atexit.register(shutil.rmtree, d, True)
H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


app.STATE = d
app.SEC_DB = os.path.join(d, "s.db")
c = sqlite3.connect(app.SEC_DB)
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, kind, repo, issue, body, created)")
c.execute("CREATE TABLE outbox(id INTEGER PRIMARY KEY, issue, body, repo, sent_at)")
for i, t in enumerate(("OLDPOST", "DIGEST-A", "DIGEST-B")):
    c.execute("INSERT INTO items(kind,repo,issue,body,created) VALUES('comment',?,77,?,?)",
              (app.REPO, t, f"2026-12-0{i + 1}"))
c.commit()
c.close()
check("missing file", app.digest_lines() == ["(no digest issue)"])
open(os.path.join(d, "major-digest-issue"), "w").write("77\n")
t = "\n".join(app.digest_lines())
check("newest 2 found", "DIGEST-A" in t and "DIGEST-B" in t)
check("third (oldest) left out", "OLDPOST" not in t)
open(os.path.join(d, "major-digest-issue"), "w").write("junk")
check("bad file", app.digest_lines() == ["(no digest issue)"])
open(os.path.join(d, "major-digest-issue"), "w").write("77")
app.RECEPTION = os.path.join(d, "rec")
os.makedirs(app.RECEPTION)
app.WIKI_MD = os.path.join(d, "w")
os.makedirs(app.WIKI_MD)
app.refresh_reception()
r = open(os.path.join(app.RECEPTION, "recent.md")).read()
sec = r.split("Latest digest", 1)[-1]
check("recent.md section has both", "Latest digest" in r and "DIGEST-A" in sec and "DIGEST-B" in sec)
check("prompt names the section", "Latest digest" in app.RECEPTION_PROMPT)
print("failed", fails)
sys.exit(1 if fails else 0)
