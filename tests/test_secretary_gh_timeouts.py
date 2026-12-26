"""#3251 (card LL, #3152): every subprocess.run in tools/secretary has
a timeout; a timeout acts like a failed call; check_taken and
discover_runs hold no write lock over a gh call."""
import ast, atexit, importlib.machinery, importlib.util, io, os
import shutil, sqlite3, subprocess, sys, tempfile, contextlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEC = os.path.join(ROOT, "tools", "secretary")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
DB = os.path.join(T, "s.db")
LOG = os.path.join(T, "lock.log")
fails = 0


def check(name, ok, info=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name, "" if ok else info)
    fails += 0 if ok else 1


# 1. AST scan: no subprocess.run without timeout=
bad = [n.lineno for n in ast.walk(ast.parse(open(SEC).read()))
       if isinstance(n, ast.Call) and ast.unparse(n.func) == "subprocess.run"
       and not any(k.arg == "timeout" for k in n.keywords)]
check("every subprocess.run has timeout=", not bad, f"lines {bad}")

# Fake gh: on a comments or actions/runs call, try the write lock.
GH = os.path.join(T, "gh")
open(GH, "w").write(f"""#!{sys.executable}
import sqlite3, sys, json
a = " ".join(sys.argv[1:])
if "/comments" in a or "actions/runs" in a:
    c = sqlite3.connect({DB!r}, timeout=0)
    try:
        c.execute("BEGIN IMMEDIATE"); c.rollback(); r = "ok"
    except sqlite3.OperationalError:
        r = "locked"
    open({LOG!r}, "a").write(r + "\\n")
print(json.dumps({{"workflow_runs": [{{"id": len(a), "status": "queued"}}]}}
                 if "actions/runs" in a else []))
""")
os.chmod(GH, 0o755)
os.environ.update(SECRETARY_DB=DB, REPO="o/n", GH=GH, BOARD_CMD="",
                  SECRETARY_REPOS=os.path.join(T, "none.conf"), TAKEN_MIN="0")
ld = importlib.machinery.SourceFileLoader("secretary", SEC)
spec = importlib.util.spec_from_loader("secretary", ld)
s = importlib.util.module_from_spec(spec)
ld.exec_module(s)

# 2. TimeoutExpired -> the failed-call result, no traceback
real = subprocess.run


def hang(*a, **k):
    raise subprocess.TimeoutExpired(a[0] if a else "x", k.get("timeout"))


def outcome(f, *a):
    err = io.StringIO()
    s.subprocess.run = hang
    try:
        with contextlib.redirect_stderr(err):
            return ("ret", f(*a), err.getvalue())
    except SystemExit as e:
        return ("exit", e.code, err.getvalue())
    finally:
        s.subprocess.run = real


o = outcome(s.gh_json, "repos/o/n/issues")
check("gh_json timeout dies like a failed call",
      o[:2] == ("exit", 1) and "failed" in o[2], o)
os.environ["BOARD_CMD"] = "/bin/true"
o = outcome(s.board, "x")
os.environ["BOARD_CMD"] = ""
check("board timeout returns False", o[:2] == ("ret", False), o)
c = s.db()
c.execute("INSERT INTO items(gh_key, kind, issue, repo) VALUES"
          "('comment:9:5','comment',5,'o/n')")
c.commit()
iid = c.execute("SELECT id FROM items").fetchone()[0]
o = outcome(s.react, c, iid, "+1")
check("react timeout dies like a failed call",
      o[:2] == ("exit", 1) and "reaction failed" in o[2], o)

# 3. no write lock over gh: two taken items, two repos of new runs
c.execute("DELETE FROM items")
for n in (1, 2):
    c.execute("INSERT INTO items(gh_key, kind, issue, repo, status, given_at,"
              " created) VALUES(?, 'comment', ?, 'o/n', 'taken',"
              " '2000-01-01T00:00:00Z', '2000-01-01T00:00:00Z')", (f"k{n}", n))
c.commit()
s.check_taken(c)
s.discover_runs(c, ["o/a", "o/bb"])
got = open(LOG).read().split()
check("each comments/runs gh call gets the lock (4 calls)",
      got == ["ok"] * 4, got)
check("both repos' runs were saved",
      c.execute("SELECT COUNT(*) FROM runs").fetchone()[0] == 2)
print("FAIL" if fails else "ALL PASS")
sys.exit(1 if fails else 0)
