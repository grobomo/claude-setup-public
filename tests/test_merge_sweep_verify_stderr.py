#!/usr/bin/env python3
"""#2054: the merge sweep's board verify after a merge.
(a) PR 1791's How-to-test steps pass board's post path through the
    real secretary (no refusal, so no rc 2);
(b) a refused verify logs the refusal's stderr line;
(c) the verify-failed alert queues in a real secretary db (rc 0).
Fake gh, temp db; never the live board."""
import atexit, shutil, contextlib, io, importlib.machinery, importlib.util, os, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
fails = 0


def load(name, path):
    ld = importlib.machinery.SourceFileLoader(name, path)
    spec = importlib.util.spec_from_loader(name, ld)
    m = importlib.util.module_from_spec(spec)
    ld.exec_module(m)
    return m


def check(name, ok, info=""):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    if not ok:
        fails += 1
        print("      " + str(info)[:600])


def script(name, text):
    p = os.path.join(T, name)
    with open(p, "w") as f:
        f.write(text)
    os.chmod(p, 0o755)
    return p


# gh stub: issue/repo reads answer, nothing reaches GitHub.
gh = script("gh", "#!/bin/sh\ncase \"$*\" in *full_name*) echo o/r;;"
            " *) echo '{}';; esac\n")
sec = script("sec", f"#!/bin/sh\nexec python3 -I {ROOT}/tools/secretary \"$@\"\n")
os.environ.update(GH=gh, REPO="o/r", SECRETARY_DB=os.path.join(T, "s.db"),
                  LINK_REPO="", BOARD_CMD="", CLAUDE_AGENT="claude",
                  SECRETARY=sec, STATE_DIR=T, CLAIM_GATE_HOOK="/nonexistent",
                  PAIN_CMD="true")
sweep = load("sweep", os.path.join(ROOT, "tools", "route-merge-green-prs"))
board = load("board", os.path.join(ROOT, "tools", "board"))
board.conf = lambda: {"REPO": "o/r"}

# (a)
body = open(os.path.join(ROOT, "tests", "fixtures", "pr-1791-body.md")).read()
steps = sweep.test_section(body)
err = io.StringIO()
try:
    with contextlib.redirect_stderr(err):
        board.Board.post_test_steps(None, "2037", steps)
    rc = 0
except SystemExit as e:
    rc = e.code
check("(a) PR 1791 steps: board posts them, rc 0", rc == 0 and steps,
      f"rc {rc}: {err.getvalue()}")


# (b), (c): sweep.verify with a board that refuses on stderr


def run_verify(board_cmd, sec_cmd):
    sw = sweep.Sweep.__new__(sweep.Sweep)
    sw.repo, sw.dry, sw.board, sw.sec = "o/r", False, board_cmd, sec_cmd
    sw.gh = script("gh2", "#!/bin/sh\npython3 -c 'import json,sys;"
                   "print(json.dumps({\"body\":open(sys.argv[1]).read()}))' "
                   f"{ROOT}/tests/fixtures/pr-1791-body.md\n")
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        sw.verify("PR 1791 (#2037, claude3)", "1791", "2037")
    return out.getvalue()


refuse = script("board-refuse", "#!/bin/sh\necho 'board: #2037: secretary"
                " say refused the test steps: TEST-CAUSE' >&2\nexit 2\n")
log = run_verify(refuse, sec)
check("(b) refused verify: log names the stderr cause",
      "failed (rc 2): board: #2037: secretary say refused the test steps:"
      " TEST-CAUSE" in log, log)
check("(c) verify-failed alert queued (no 'could not queue')",
      "could not queue" not in log, log)
import sqlite3
row = sqlite3.connect(os.environ["SECRETARY_DB"]).execute(
    "SELECT body FROM items WHERE kind='alert' AND title LIKE"
    " '#2037 merged, board verify failed'").fetchone()
check("(c) alert row is in the db and carries the cause",
      row and "TEST-CAUSE" in row[0], row)
bad_sec = script("sec-bad", "#!/bin/sh\necho 'database is locked' >&2\nexit 1\n")
log = run_verify(refuse, bad_sec)
check("(b) failed alert: log names its stderr cause",
      "could not queue the verify-failed alert (rc 1): database is locked"
      in log, log)
print(f"{'FAIL' if fails else 'OK'}: {fails} failure(s)")
sys.exit(1 if fails else 0)
