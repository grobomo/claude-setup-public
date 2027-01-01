#!/usr/bin/env python3
"""#3425 fixture: route-merge-green-prs merges PR 7 (fake gh); the board
verify args it builds feed the real board code, with secretary_say stubbed."""
import atexit, contextlib, importlib.machinery, importlib.util, io, os, shutil, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
fails = 0
SHA = "5e1f" * 10
STEPS = "How to test #99:\n1. Open the app.\nTap ok if it works, problem if not."


def load(name, path):
    ld = importlib.machinery.SourceFileLoader(name, path)
    m = importlib.util.module_from_spec(importlib.util.spec_from_loader(name, ld))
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
    open(p, "w").write(text)
    os.chmod(p, 0o755)
    return p


body = os.path.join(T, "body.txt")
open(body, "w").write("## How to test\n1. Open the app.\n\nTap ok if it works, problem if not.\n")
gh = script("gh", "#!/bin/sh\ncase \"$*\" in\n"
            "*mergeCommit*) echo '{\"mergeCommit\":{\"oid\":\"%s\"}}';;\n"
            "*) python3 -c 'import json,sys;print(json.dumps({\"body\":open(sys.argv[1]).read()}))' %s;;\nesac\n"
            % (SHA, body))
argv = os.path.join(T, "board.argv")
board_fake = script("board", "#!/bin/sh\nprintf '%s\\0' \"$@\" >" + argv + "\ncp \"$4\" " + T + "/steps.txt\n")
os.environ.update(STATE_DIR=T, PAIN_CMD="true", BOARD_CMD="")
sweep = load("sweep", os.path.join(ROOT, "tools", "route-merge-green-prs"))
board = load("board", os.path.join(ROOT, "tools", "board"))

sw = sweep.Sweep.__new__(sweep.Sweep)
sw.repo, sw.dry, sw.board, sw.sec, sw.gh = "o/p", False, board_fake, "true", gh
with contextlib.redirect_stdout(io.StringIO()):
    sw.verify("PR 7", "7", "99")
args = open(argv).read().split("\0")
done = args[args.index("--done") + 1] if "--done" in args else ""

# retry: a board that refuses --done must be called again without it
calls = os.path.join(T, "calls")
flaky = script("flaky", "#!/bin/sh\necho \"$*\" >>" + calls + "\ncase \"$*\" in *--done*) exit 2;; esac\n")
sw.board = flaky
with contextlib.redirect_stdout(io.StringIO()):
    sw.verify("PR 7", "7", "99")
rows = [x for x in open(calls).read().splitlines() if x.startswith("verify")]
check("5 --done refused: verify retried once without it",
      len(rows) == 2 and "--done" in rows[0] and "--done" not in rows[1], rows)

posted = []
board.secretary_say = lambda n, text, what, relay=False: posted.append(text)


def post(done_text):
    posted.clear()
    sys.argv = ["board", "verify", "99", "--test-text", STEPS] + (["--done", done_text] if done_text else [])
    b = board.Board.__new__(board.Board)
    b.post_test_steps = lambda n, steps, d="": board.Board.post_test_steps(b, n, steps, d)
    b.move = lambda *a, **k: None
    b._status, b._found = {}, None
    board.qa_set = lambda *a: None
    board.qa_hours = lambda: 48
    note, steps, no_test, dn = board.verify_args(sys.argv[3:])
    with contextlib.redirect_stdout(io.StringIO()):
        b.verify("99", note, steps, no_test, dn)
    return posted[0] if posted else ""


text = post(done)
check("1 sweep passes --done with PR 7 and the merge sha",
      done.startswith("Done: merged PR 7 as " + SHA), done)
check("2 comment starts 'Done: merged PR 7 as SHA'",
      text.startswith("Done: merged PR 7 as " + SHA), text)
lines = text.splitlines()
check("3 then Evidence: the merge sha, then the test steps",
      lines[1] == "Evidence: " + SHA and "How to test" in text.split("Evidence:")[1], text)
plain = post("")
check("4 no --done: only the test steps", plain.startswith("How to test #99") and "Done:" not in plain, plain)
print(("FAIL" if fails else "OK") + f": {fails} failure(s)")
sys.exit(1 if fails else 0)
