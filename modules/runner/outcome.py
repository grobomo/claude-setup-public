"""Outcome of one run (rebuild Phase 4-3, #1776).

run-task calls finish() after claude exits with a valid handoff, and
session_state() on every run. In order:
 1 done check: a `done` handoff is not trusted. If the role file names
   `done_check` (argv), it runs with TASK_ID set; a non-zero exit turns
   the status into `continue` and keeps the check output in the entry,
   so the next brief shows it (master plan 6.3).
 2 the handoff becomes a journal entry of type `handoff` (decision 0153).
   If the hub refuses it, the lease is released, never completed: the
   next run must not start with no handoff.
 3 `pain` becomes POST /pain; each question a message to `user`.
 4 the lease ends: done -> complete, continue/blocked -> release.
SESSION_STATE: write-session-state.py (the user's context-reset port,
reused, not rewritten) renders the run transcript; the text goes into a
`session_state` entry. A missing transcript is noted, never fatal.
Stdlib only.
"""
import glob
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.realpath(__file__))
WSS = os.path.join(HERE, "..", "claude", "continuous-work", "write-session-state.py")
CHECK_TIMEOUT = 300
TAIL = 2000


def run_done_check(role, task_id, cwd=None):
    """(ok, output). No check in the role file: (True, None)."""
    argv = role.get("done_check")
    if not argv:
        return True, None
    try:
        p = subprocess.run(argv, cwd=cwd, env=dict(os.environ, TASK_ID=task_id),
                           capture_output=True, text=True, timeout=CHECK_TIMEOUT)
    except (OSError, subprocess.TimeoutExpired) as e:
        return False, "done check did not run: %s" % e
    out = (p.stdout + p.stderr)[-TAIL:]
    return p.returncode == 0, "exit %d: %s" % (p.returncode, out)


def find_transcript(session_id, projects_dir=None):
    """Path of SESSION_ID.jsonl under the Claude projects dir, or None."""
    if not session_id or not re.fullmatch(r"[A-Za-z0-9-]{1,80}", session_id):
        return None
    d = projects_dir or os.environ.get("RUNNER_PROJECTS_DIR") or \
        os.path.expanduser("~/.claude/projects")
    hits = sorted(glob.glob(os.path.join(d, "*", session_id + ".jsonl")))
    return hits[0] if hits else None


def session_state(hub, task_id, run_id, session_id, projects_dir=None):
    """Write a session_state journal entry. Returns its body."""
    t = find_transcript(session_id, projects_dir)
    body = {"run_id": run_id, "session_id": session_id or ""}
    if t is None:
        body["note"] = "no transcript for this run; the handoff alone carries on"
    else:
        with tempfile.TemporaryDirectory() as tmp:
            out = os.path.join(tmp, "state.md")
            p = subprocess.run([sys.executable, "-I", WSS, "--transcript", t, "--out", out],
                               capture_output=True, text=True, timeout=60)
            if p.returncode == 0 and os.path.exists(out):
                with open(out) as f:
                    body["text"] = f.read()
            else:
                body["note"] = "write-session-state failed: %s" % p.stderr[-500:]
    try:
        hub("POST", "/journal", {"task": task_id, "type": "session_state", "body": body})
    except OSError:
        pass  # the handoff entry is the one that must land
    return body


def finish(hub, role, task_id, lease_id, run_id, handoff, cwd=None):
    """Steps 1-4. Returns (exit code, final status)."""
    status = handoff["status"]
    entry = {"run_id": run_id, "status": status, "summary": handoff["summary"]}
    if status == "done":
        ok, out = run_done_check(role, task_id, cwd)
        if out is not None:
            entry["done_check"] = {"ok": ok, "output": out}
        if not ok:
            status = entry["status"] = "continue"
            entry["model_status"] = "done"
    for k in ("pain", "questions"):
        if handoff.get(k):
            entry[k] = handoff[k]
    st, _ = hub("POST", "/journal", {"task": task_id, "type": "handoff", "body": entry})
    if st != 201:
        print("run-task: hub refused the handoff (%s); releasing" % st, file=sys.stderr)
        hub("POST", "/leases/%s/release" % lease_id, {})
        return 1, status
    if handoff.get("pain"):
        hub("POST", "/pain", {"kind": "run.pain", "text": handoff["pain"], "task_id": task_id,
                              "source": "runner", "fingerprint": "run.pain:" + task_id})
    for q in handoff.get("questions") or []:
        hub("POST", "/messages", {"to": "user", "type": "question",
                                  "body": "Task %s asks: %s" % (task_id, q)})
    if status == "done":
        st, _ = hub("POST", "/leases/%s/complete" % lease_id, {"result": {"handoff": entry}})
    else:
        st, _ = hub("POST", "/leases/%s/release" % lease_id, {})
    if st != 200:
        print("run-task: hub refused the lease end (%s)" % st, file=sys.stderr)
        return 1, status
    return 0, status
