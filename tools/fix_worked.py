#!/usr/bin/env python3
"""fix_worked (#4859, dl-d30b9b5b): did a merged prevention card's fix work?

  tools/check-fix-worked [--dry-run]

Reads closed cards that carry a "Proof signal:" line (same SIG as
tools/rca_system.py) and closed MIN_DAYS to MAX_DAYS ago. A card whose
comments already hold MARK is skipped (noted once). The signal is
measured only if it holds a `backticked` check of an allowed form
(bash tests/X.sh, python3 -I tests/X.py, grep -q TEXT FILE, test -f
FILE), run without a shell in the repo root:
  exit 0 -> note "pass"
  else   -> note "miss" with the output, then the mover requeues the
            card: tools/board move N Queued (never by hand-editing).
No backticked check: note "unchecked" (a person reads the metric); no
requeue. Env: GH_BIN, BOARD_BIN, REPO (optional -R), FIX_WORKED_NOW
(epoch seconds, tests). Exit 0 ok, 1 a step failed.
"""
import datetime
import json
import os
import re
import shlex
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from rca_system import SIG  # noqa: E402

ROOT = os.path.realpath(os.path.join(os.path.dirname(os.path.realpath(__file__)), ".."))
MIN_DAYS, MAX_DAYS, TIMEOUT = 3, 14, 55
MARK = "<!-- fix-worked -->"
TICK = re.compile(r"`([^`]+)`")
ALLOWED = re.compile(r"^(bash tests/[\w.-]+\.sh|python3 -I tests/[\w.-]+\.py"
                     r"|grep -q [\w.:/-]+ [\w./-]+|test -f [\w./-]+)$")


def check_of(signal):
    """The first allowed backticked command in the signal text, else ''."""
    for c in TICK.findall(signal):
        c = c.strip()
        if ALLOWED.match(c) and ".." not in c:
            return c
    return ""


def run_check(cmd):
    try:
        p = subprocess.run(shlex.split(cmd), cwd=ROOT, capture_output=True, text=True,
                           errors="replace", timeout=TIMEOUT)
    except subprocess.TimeoutExpired:
        return 1, "timed out after %d s" % TIMEOUT
    except OSError as e:
        return 1, str(e)
    return p.returncode, (p.stdout + p.stderr).strip()[-600:]


def age_days(closed_at, now):
    t = datetime.datetime.strptime(closed_at, "%Y-%m-%dT%H:%M:%SZ").replace(
        tzinfo=datetime.timezone.utc).timestamp()
    return (now - t) / 86400.0


def gh(*a):
    return subprocess.run([os.environ.get("GH_BIN", "gh")] + list(a),
                          capture_output=True, text=True, errors="replace")


def main(argv):
    dry = argv == ["--dry-run"]
    if argv and not dry:
        print(__doc__)
        return 2
    now = float(os.environ.get("FIX_WORKED_NOW") or datetime.datetime.now().timestamp())
    repo = os.environ.get("REPO") or os.environ.get("PUBLIC_REPO") or ""
    if not repo:
        print("no REPO or PUBLIC_REPO set")
        return 2
    r = gh("issue", "list", "--state", "closed", "--limit", "300", "--json",
           "number,body,closedAt,comments", "-R", repo)
    if r.returncode:
        print("check-fix-worked: gh list failed: " + r.stderr.strip()[:200])
        return 1
    bad = 0
    for c in json.loads(r.stdout or "[]"):
        m = SIG.search(c.get("body") or "")
        if not m or not c.get("closedAt"):
            continue
        if not MIN_DAYS <= age_days(c["closedAt"], now) <= MAX_DAYS:
            continue
        if any(MARK in (x.get("body") or "") for x in c.get("comments") or []):
            continue
        n, cmd = c["number"], check_of(m.group(1))
        if cmd:
            rc, out = run_check(cmd)
            verdict = "pass" if rc == 0 else "miss"
        else:
            verdict, out = "unchecked", ""
        body = "[L4 fix-worked] %s\nFix-worked check: %s.\nProof signal: %s\n" % (MARK, verdict, m.group(1).strip())
        if cmd:
            body += "Ran: %s (exit %d)\n%s\n" % (cmd, rc, out)
        if verdict == "unchecked":
            body += "No runnable check in the signal: read the metric.\n"
        print("#%d %s" % (n, verdict))
        if dry:
            continue
        if gh("issue", "comment", str(n), "-b", body, "-R", repo).returncode:
            bad = 1
            continue  # not noted: try again next day
        if verdict == "miss":
            p = subprocess.run([os.environ.get("BOARD_BIN", os.path.join(ROOT, "tools", "board")),
                                "move", str(n), "Queued"], capture_output=True, text=True)
            if p.returncode:
                print("#%d requeue failed: %s" % (n, p.stderr.strip()[:200]))
                bad = 1
    return bad


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
