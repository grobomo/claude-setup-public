"""import-board driver (#3030): see run."""
import contextlib
import io
import os
import subprocess
import sys

sys.path.insert(0, os.environ["HARNESS_DIR"])
import runnerlib as L  # noqa: E402

sys.path.insert(0, os.path.join(os.environ["REPO"], "modules", "ingest"))
import board_day1  # noqa: E402

board_day1.now_iso = lambda: "2026-12-21T10:00:00Z"

ING = os.path.dirname(board_day1.__file__)
HERE = os.path.join(os.environ["HARNESS_DIR"], "scenarios", "import-board")
SOCK, LOG = os.environ["HUB_SOCK"], os.environ["FAKE_GH_LOG"]
STATE = os.path.join(L.TMP, "hub-state", "board-follow.since")
EXPORT = os.path.join(L.TMP, "hub-state", "board-export.json")
ENV = dict(os.environ, PATH=os.path.join(HERE, "bin") + os.pathsep + os.environ["PATH"])  # fake `board`


def run(tool, *args):
    r = subprocess.run([sys.executable, "-I", os.path.join(ING, tool), "--socket", SOCK] + list(args),
                       capture_output=True, text=True, env=ENV)
    print(r.stdout + r.stderr, end="")
    return r.returncode, r.stdout


def day1():
    """board_day1 in-process with T0 pinned (the fake gh has one recorded catch-up page)."""
    sys.argv = ["board_day1.py", "--socket", SOCK, "--repo", "OWNER/board",
                "--state-file", STATE, "--export-file", EXPORT]
    os.environ["PATH"] = ENV["PATH"]
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        rc = board_day1.main(sys.argv[1:])
    print(buf.getvalue(), end="")
    return rc, buf.getvalue()


def tasks():
    return L.api("GET", "/tasks")["tasks"]


rc, out = day1()
L.check(rc == 0 and "open_cards=40" in out, "day-1 import of 40 open cards ends")
L.check(out.count("=5") >= 8 and "mismatches=0" in out, "all 8 columns seen, verify prints zero mismatches")
first = tasks()
nums = sorted(t["payload"]["board_card"] for t in first)
L.check(nums == list(range(3101, 3141)), "one task per card: %d tasks" % len(nums))
L.check(all(t.get("hold") == "imported" for t in first), "every imported task has hold 'imported'")
rc, out = run("import_board.py", "--export", EXPORT)
L.check(rc == 0 and "imported=0 cards=40 differences=0" in out, "a second import creates nothing")
L.check(len(tasks()) == 40, "still 40 tasks after the second import")
rc, out = day1()
L.check(rc == 1 and "nothing changed" in out and len(tasks()) == 40, "a second day-1 run refuses, adds no task")
rc, out = run("verify.py", "--repo", "OWNER/board")
L.check(rc == 0 and "mismatches=0" in out, "a later verify still prints zero mismatches")
lines = open(LOG).read().splitlines()
L.check(lines and all(x.startswith("READ api ") for x in lines), "fake gh log has only reads: %d calls" % len(lines))
L.cleanup()
