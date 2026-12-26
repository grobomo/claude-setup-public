"""#3268 (part of #1728): secretary db() opens the DB in WAL mode,
so an open reader never blocks a write."""
import importlib.machinery, importlib.util, os, sqlite3
import sys, tempfile, time, atexit, shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEC = os.path.join(ROOT, "tools", "secretary")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
DB = os.path.join(T, "s.db")
os.environ["SECRETARY_DB"] = DB
os.environ["SECRETARY_DB_TIMEOUT"] = "2"
ld = importlib.machinery.SourceFileLoader("secretary", SEC)
spec = importlib.util.spec_from_loader("secretary", ld)
sec = importlib.util.module_from_spec(spec)
ld.exec_module(sec)
fails = 0


def check(name, ok, info=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name, "" if ok else info)
    fails += 0 if ok else 1


c = sec.db()
mode = c.execute("PRAGMA journal_mode").fetchone()[0]
check("db() opens in WAL mode", mode == "wal", mode)
c.close()

# Reader holds an open read transaction in another connection.
r = sqlite3.connect(DB, isolation_level=None)
r.execute("BEGIN")
r.execute("SELECT count(*) FROM meta").fetchone()
t = time.time()
ok, err = True, ""
try:
    w = sec.db()
    w.execute("INSERT OR REPLACE INTO meta(k, v) VALUES ('x', '1')")
    w.commit()
    w.close()
except sqlite3.OperationalError as e:
    ok, err = False, str(e)
dt = time.time() - t
r.execute("COMMIT")
r.close()
check("write commits within 2 s while a reader is open",
      ok and dt < 2, f"{err} {dt:.1f}s")
print("FAIL" if fails else "OK", f"{fails} failure(s)")
sys.exit(1 if fails else 0)
