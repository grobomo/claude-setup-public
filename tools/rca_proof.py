#!/usr/bin/env python3
"""rca_proof (#4882, part of #1728): measure each RCA's proof signal.

  tools/check-rca-proof [--dry-run] [ROOT]

For each wiki/rca page numbered FIRST or later whose "## System that prevents
it" section has a "Check: COMMAND" line, and whose page landed (first git
commit) at least MIN_AGE s ago: run COMMAND (no shell, repo root, TIMEOUT s,
at most once per RECHECK s). Exit 0 = the signal holds. A failing check raises
ONE alert (secretary add-local alert) per RCA number; it is raised again only
after the check passed in between. "Check: manual WHY" is never run (a person
reads the metric). COMMAND must be one of the ALLOWED forms: a command in a
page is data, so it may only name a repo test, repo tool or grep/test.
Env: SECRETARY_CMD, STATE_DIR (default ~/.local/state/claude-setup),
RCA_PROOF_NOW (epoch, tests). Exit 0 always but 2 on a usage error.
"""
import json
import os
import re
import shlex
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
from atomic_write import write_atomic  # noqa: E402
import rca_system  # noqa: E402

MIN_AGE, RECHECK, TIMEOUT = 3600, 5 * 3600, 55
def landed(root, rel):
    """Epoch of the first commit that added the page, else 0."""
    try:
        out = subprocess.run(["git", "-C", root, "log", "--diff-filter=A", "--format=%ct", "--", rel],
                             capture_output=True, text=True, timeout=30).stdout.split()
    except (OSError, subprocess.SubprocessError):
        return 0
    return int(out[-1]) if out else 0


def run(root, cmd):
    try:
        p = subprocess.run(shlex.split(cmd), cwd=root, capture_output=True, text=True,
                           errors="replace", timeout=TIMEOUT)
    except (OSError, subprocess.SubprocessError) as e:
        return 1, type(e).__name__
    return p.returncode, (p.stdout + p.stderr).strip()[-300:]


def main(argv):
    dry = "--dry-run" in argv
    args = [a for a in argv if a != "--dry-run"]
    root = os.path.realpath(args[0] if args else os.path.join(HERE, ".."))
    now = int(os.environ.get("RCA_PROOF_NOW") or time.time())
    sec = shlex.split(os.environ.get("SECRETARY_CMD") or os.path.join(HERE, "secretary"))
    sf = os.path.join(os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup"),
                      "rca-proof.json")
    try:
        st = json.load(open(sf))
    except (OSError, ValueError):
        st = {}
    if not isinstance(st, dict):
        st = {}
    d = os.path.join(root, "wiki", "rca")
    for n in sorted(os.listdir(d)):
        k = rca_system.number(n)
        if k is None or k < rca_system.FIRST:
            continue
        rel = "wiki/rca/" + n
        kind, cmd = rca_system.check_of(open(os.path.join(d, n), encoding="utf-8", errors="replace").read())
        if kind != "cmd":
            continue
        key = "%04d" % k
        row = st.get(key) if isinstance(st.get(key), dict) else {}
        t = landed(root, rel)
        if not t or now - t < MIN_AGE or now - row.get("ran", 0) < RECHECK:
            continue
        rc, out = run(root, cmd)
        print("%s: %s (%s)" % (key, "holds" if rc == 0 else "FAILS", cmd))
        if dry:
            continue
        row["ran"] = now
        if rc == 0:
            row["alerted"] = False
        elif not row.get("alerted"):
            body = "RCA %s proof check failed: %s\nexit %d: %s\nSee %s" % (key, cmd, rc, out, rel)
            try:
                r = subprocess.run(sec + ["add-local", "alert", "rca %s proof check fails" % key, body],
                                   capture_output=True, text=True, timeout=120)
                row["alerted"] = r.returncode == 0
            except (OSError, subprocess.SubprocessError):
                row["alerted"] = False
        st[key] = row
    if not dry:
        try:
            os.makedirs(os.path.dirname(sf), exist_ok=True)
            write_atomic(sf, json.dumps(st))
        except OSError as e:
            print("check-rca-proof: cannot save state: " + type(e).__name__)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
