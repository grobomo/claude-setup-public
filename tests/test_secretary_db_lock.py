"""#3152: migrate() writes only when a row needs a repo; DB wait env."""
import importlib.machinery, importlib.util, os, sqlite3, subprocess
import sys, tempfile, time, atexit, shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEC = os.path.join(ROOT, "tools", "secretary")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
GH = os.path.join(T, "gh")
open(GH, "w").write("#!/bin/sh\necho '[]'\n")
os.chmod(GH, 0o755)
DB = os.path.join(T, "s.db")
ENV = dict(os.environ, SECRETARY_DB=DB, REPO="o/n", GH=GH, BOARD_CMD="",
           SECRETARY_REPOS=os.path.join(T, "none.conf"))
fails = 0


def check(name, ok, info=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name, "" if ok else info)
    fails += 0 if ok else 1


def status(extra=None):
    t = time.time()
    r = subprocess.run([sys.executable, SEC, "status"], env=dict(ENV, **(extra or {})),
                       capture_output=True, text=True, timeout=60)
    return r, time.time() - t


r, _ = status()
check("status creates the DB", r.returncode == 0, r.stderr)
c = sqlite3.connect(DB)
for i, k in enumerate(("review", "sketch", "chat", "alert")):
    c.execute("INSERT INTO items(gh_key, kind, issue, title) VALUES(?,?,?,?)",
              (f"k{i}", k, i, "t"))
c.commit()
c.execute("BEGIN IMMEDIATE")
r, dt = status({"SECRETARY_DB_TIMEOUT": "1"})
check("status under write lock exits 0 fast", r.returncode == 0 and dt < 3,
      f"rc={r.returncode} dt={dt:.1f} {r.stderr[-200:]}")
c.rollback()
c.execute("INSERT INTO items(gh_key, kind, issue, title) VALUES('c1','comment',9,'t')")
c.commit()
r, _ = status()
row = c.execute("SELECT repo FROM items WHERE gh_key='c1'").fetchone()
check("comment row gets repo", row and row[0] == "o/n", str(row))

mod = importlib.machinery.SourceFileLoader("secretary_mod", SEC)
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("secretary_mod", mod))
mod.exec_module(m)
real = sqlite3.connect
seen = []
m.sqlite3.connect = lambda *a, **k: (seen.append(k.get("timeout")), real(*a, **k))[1]
os.environ["SECRETARY_DB"] = DB
for val, want in ((None, 20), ("abc", 20), ("0", 20), ("-3", 20), ("1.5", 1.5)):
    os.environ.pop("SECRETARY_DB_TIMEOUT", None)
    if val is not None:
        os.environ["SECRETARY_DB_TIMEOUT"] = val
    seen.clear()
    m.db().close()
    check(f"db timeout for {val}", seen == [want], str(seen))
sys.exit(1 if fails else 0)
