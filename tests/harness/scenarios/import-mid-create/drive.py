"""import-mid-create driver (#1803): see run. Fake gh serves the board after the edits."""
import os
import subprocess
import sys

sys.path.insert(0, os.environ["HARNESS_DIR"])
import runnerlib as L  # noqa: E402

ING = os.path.join(os.environ["REPO"], "modules", "ingest")
HERE = os.path.join(os.environ["HARNESS_DIR"], "scenarios", "import-mid-create")
ENV = dict(os.environ, PATH=os.path.join(HERE, "bin") + os.pathsep + os.environ["PATH"])  # fake `board` (#3036)
T0, SOCK = "2026-12-21T10:00:00Z", os.environ["HUB_SOCK"]


def run(tool, *args):
    r = subprocess.run([sys.executable, "-I", os.path.join(ING, tool), "--socket", SOCK] + list(args),
                       capture_output=True, text=True, env=ENV)
    print(r.stdout + r.stderr, end="")
    return r.returncode, r.stdout


def board(tool, *args):
    return run(tool, *(list(args) + ["--repo", "OWNER/board"]))


rc, _ = run("follow.py", "import", "--export", os.path.join(HERE, "first-pass.json"))
L.check(rc == 0, "main pass imports the first-pass snapshot")
rc, out = board("verify.py", "--since", T0)
miss = [x for x in out.splitlines() if x.startswith("MISMATCH")]
L.check(rc == 1 and len(miss) == 2, "without catch-up verify reports exactly 2 mismatches")
L.check("MISMATCH #202 labels:" in out and "MISMATCH #204 present:" in out, "they are #202 labels and #204 present")
rc, out = board("follow.py", "catchup", "--since", T0)
L.check(rc == 0, "catch-up ends")
rc, out = board("verify.py", "--since", T0)
L.check(rc == 0 and "mismatches=0" in out, "after catch-up verify prints zero mismatches")
rc, out = board("follow.py", "catchup", "--since", T0)
L.check(rc == 0 and "pass 1: 0 changed" in out, "a second catch-up changes nothing")
tasks = L.api("GET", "/tasks")["tasks"]
nums = sorted(t["payload"]["board_card"] for t in tasks)
L.check(nums == [201, 202, 204], "one task per open card, no duplicates: %s" % nums)
L.cleanup()
