#!/usr/bin/env python3
"""Watch gsu (claude-sudo-window) runs and queue a failed one for
Claude at once (#97). Read-only on the log; never runs anything.

A run fails when a step that is not a gsu-check exits non-zero, or
when the run was STOPPED. A gsu-check exiting 1 is a normal gate.
Each run folder is reported at most once (state file).

Env: GSU_LOGROOT (default /var/log/claude-sudo-window), SECRETARY
(default: tools/secretary next to this repo), STATE_DIR.
Exit: 0 ok (queued or nothing to do), 1 queueing failed.
"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.environ.get("GSU_LOGROOT", "/var/log/claude-sudo-window")
SEC = os.environ.get("SECRETARY", os.path.join(HERE, "../../../tools/secretary"))
STATE = os.path.join(os.environ.get("STATE_DIR", os.path.expanduser(
    "~/.local/state/claude-setup")), "gsu-watch-seen")
STEP = re.compile(r"^== step (\d+) \(([\w-]+)[^)]*\): ")
EXIT = re.compile(r"^== step (\d+) exit (\d+)")
TAIL = 30


def failure(lines):
    """-> text naming the failed step, or None."""
    kind = {}
    for l in lines:
        m = STEP.match(l)
        if m:
            kind[m.group(1)] = m.group(2)
            continue
        m = EXIT.match(l)
        if m and m.group(2) != "0" and kind.get(m.group(1)) != "gsu-check":
            return f"step {m.group(1)} exit {m.group(2)}"
        if l.startswith("== STOPPED"):
            return l[3:].strip()
    return None


def main():
    try:
        runs = sorted(d for d in os.listdir(ROOT) if re.fullmatch(r"\d{8}-\d{6}", d))
    except OSError:
        return 0
    seen = set(open(STATE).read().split()) if os.path.exists(STATE) else set()
    rc = 0
    for run in runs[-3:]:  # only recent runs; older ones were seen or unreadable
        if run in seen:
            continue
        d = os.path.join(ROOT, run)
        try:
            lines = open(os.path.join(d, "run.log"), encoding="utf-8",
                         errors="replace").read().splitlines()
        except OSError:
            continue
        done = os.path.exists(os.path.join(d, "audit.md"))
        bad = failure(lines)
        if not bad:
            if done:
                seen.add(run)
            continue
        try:
            title = open(os.path.join(d, "plan.md"), encoding="utf-8").readline().strip("# \n")
        except OSError:
            title = "(plan not readable)"
        issue = re.search(r"#(\d+)", title)
        body = (f"A gsu run FAILED: {bad}.\nRun: {d}\nPlan: {title}\n"
                f"Issue: {'#' + issue.group(1) if issue else 'unknown: ask the user'}\n"
                "Write the next round's sudo plan (fix + check), post it on the issue "
                "and ask for a new yes. Never run it yourself.\n\nLast log lines:\n"
                + "\n".join(lines[-TAIL:]))
        r = subprocess.run([SEC, "add-local", "gsu-fail", f"gsu run {run} failed: {bad}", body],
                           capture_output=True, text=True)
        if r.returncode != 0:
            print("watch-gsu-runs: queue failed:", r.stderr.strip(), file=sys.stderr)
            rc = 1
            continue
        print(r.stdout.strip())
        seen.add(run)
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    with open(STATE + ".tmp", "w") as f:
        f.write("\n".join(sorted(seen)) + "\n")
    os.replace(STATE + ".tmp", STATE)
    return rc


if __name__ == "__main__":
    sys.exit(main())
