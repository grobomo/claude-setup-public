#!/usr/bin/env python3
"""test_board_list_short.py: the app does not show a partial board
list, and reads every open issue (#824).

Fake board script and fake gh. Run: python3 -I test_board_list_short.py
Prints PASS/FAIL and "failed N".
"""
import atexit, shutil
import importlib.util, io, os, stat, sys, tempfile, contextlib


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


d = _tmp()
app.STATE = d
B = os.path.join(d, "board")
app.BOARD = B
CACHE = os.path.join(d, "reception-board.txt")


def board_prints(v, done, rc=0):
    """A fake `board list` with v Verify and done Done cards."""
    lines = [f"#{i} [Verify] v{i}" for i in range(1, v + 1)] + \
            [f"#{100 + i} [Done] d{i}" for i in range(done)]
    open(B, "w").write("#!/bin/sh\ncat <<'EOT'\n" + "\n".join(lines) + f"\nEOT\nexit {rc}\n")
    os.chmod(B, stat.S_IRWXU)


def build():
    """other_columns() with the cache made old; (rows, log text)."""
    if os.path.exists(CACHE):
        os.utime(CACHE, (1, 1))
    err = io.StringIO()
    with contextlib.redirect_stderr(err):
        rows = app.other_columns(wait=True)
    return rows, err.getvalue()


def n(rows, tag):
    return sum(1 for r in rows if f"[{tag}]" in r)


board_prints(12, 40)
rows, log = build()
first_log = log
check("C1 first build: all Verify, last 20 Done", n(rows, "Verify") == 12 and n(rows, "Done") == 20)
check("C2 the build logs its column counts", "board list built" in log and "'Verify': 12" in log and "'Done': 40" in log)

board_prints(7, 11)  # the partial read of #824
rows, log = build()
check("C3 far shorter list: old cache kept (12 Verify, 20 Done)", n(rows, "Verify") == 12 and n(rows, "Done") == 20)
check("C4 the log says the old one was kept", "kept the old one" in log)
check("C4b the guard logs at warning level (<4>), a normal build does not",
      log.startswith("<4>comms-app: WARNING") and "<4>" not in first_log)

rows, log = build()  # the same short list again: it is real
check("C5 a second short list in a row is accepted", n(rows, "Verify") == 7 and n(rows, "Done") == 11)

board_prints(12, 40)
rows, _ = build()
board_prints(11, 38)  # a small drop is just accepted
rows, log = build()
check("C6 a small drop is accepted at once", n(rows, "Verify") == 11 and "kept" not in log)

board_prints(1, 1, rc=1)  # exit 1: old cache, as before
rows, _ = build()
check("C7 board failure: old cache", n(rows, "Verify") == 11)

# card LO (#3262): env, warnings, old cache kept
ENVF = os.path.join(d, "env.txt")
open(B, "w").write("#!/bin/sh\nenv > " + ENVF + "\necho '#1 [Verify] v'\n")
os.chmod(B, stat.S_IRWXU)
os.environ.pop("GH_LIMIT_DIR", None)
build()
envtxt = open(ENVF).read().splitlines()
check("E1 build_other_columns: GH_LIMIT_DIR under STATE",
      f"GH_LIMIT_DIR={os.path.join(d, 'gh-limit')}" in envtxt)
check("E2 build_other_columns: BOARD_STALE_OK=1", "BOARD_STALE_OK=1" in envtxt)
os.remove(ENVF)
app.gsu_steps()
envtxt = open(ENVF).read().splitlines()
check("E3 gsu_steps: both set", f"GH_LIMIT_DIR={os.path.join(d, 'gh-limit')}" in envtxt
      and "BOARD_STALE_OK=1" in envtxt)

board_prints(5, 5)
build()
before = open(CACHE).read()
open(B, "w").write("#!/bin/sh\necho boom >&2\nexit 1\n")
os.chmod(B, stat.S_IRWXU)
rows, log = build()
check("W1 rc 1: WARNING with reason, cache unchanged",
      "<4>comms-app: WARNING board list failed: rc 1: boom" in log and open(CACHE).read() == before)
err = io.StringIO()
with contextlib.redirect_stderr(err):
    app.gsu_steps()
check("W2 gsu_steps rc 1: WARNING", "WARNING board list failed: rc 1" in err.getvalue())
open(B, "w").write("#!/bin/sh\nsleep 5\n")
os.chmod(B, stat.S_IRWXU)
app.BOARD_LIST_TIMEOUT = 0.5
rows, log = build()
check("W3 timeout: WARNING timed out, cache unchanged",
      "WARNING board list failed: timed out" in log and open(CACHE).read() == before)
err = io.StringIO()
with contextlib.redirect_stderr(err):
    app.gsu_steps()
check("W4 gsu_steps timeout: WARNING", "failed: timed out" in err.getvalue())
app.BOARD_LIST_TIMEOUT = 20

# open_issues: 3 pages (100, 100, 37) must all be read
calls = []


def fake_gh(path, *a, **k):
    page = int(path.rsplit("page=", 1)[1])
    calls.append(page)
    if page > 3:  # #1508: a wave also asks pages 4, 5
        return []
    return [{"number": i} for i in range(page * 1000, page * 1000 + (37 if page == 3 else 100))]


app.gh = fake_gh
got = app.open_issues()
check("P1 open_issues reads every page until a short one", sorted(calls) == [1, 2, 3, 4, 5] and len(got) == 237)
calls.clear()
app.OPEN_STATE.clear()  # #1508: a cold read
app.OPEN_PAGES = 2
check("P2 page cap stops the loop", len(app.open_issues()) == 200 and sorted(calls) == [1, 2])
print(f"failed {fails}")
sys.exit(1 if fails else 0)
