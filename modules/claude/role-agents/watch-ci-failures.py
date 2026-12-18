#!/usr/bin/python3 -I
"""watch-ci-failures: CI failure watcher, no LLM (#983, phase 1 of #978).

Usage: watch-ci-failures.py

One `gh api` call lists the failed workflow runs of the repo. Each run id
not seen before gets its failed job names and a capped log tail, and one JSON
line is appended to STATE_DIR/roles/ci/inbox.jsonl (triaged=false).
Seen ids live in STATE_DIR/roles/ci/seen.json (newest 2000).

First run ever (no seen.json): the failures that exist are marked seen and
NOT added to the inbox (no flood).
Any gh error: one log line, exit 0, nothing written (seen.json untouched).
While STATE_DIR/STOP-ALL exists: do nothing.

Env: CI_REPO (OWNER/NAME; default: the checkout's repo via gh), GH (gh
binary, tests), STATE_DIR (default ~/.local/state/claude-setup).
Exit 0 always, except 2 when no repo can be found.
"""
import json, os, re, subprocess, sys, tempfile
from datetime import datetime

SEEN_CAP = 2000
TAIL_LINES = 150
TAIL_BYTES = 20 * 1024
HERE = os.path.dirname(os.path.abspath(__file__))


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")


def log(msg):
    print(f"{datetime.now():%F %T} watch-ci-failures: {msg}", flush=True)


def gh(*args):
    r = subprocess.run([os.environ.get("GH") or "gh", *args],
                       capture_output=True, text=True, timeout=120)
    if r.returncode:
        raise RuntimeError((r.stderr or r.stdout).strip()[:200] or "gh failed")
    return r.stdout


def resolve_repo():
    """CI_REPO, else the checkout's own repo via gh (same as report-ci-health)."""
    repo = os.environ.get("CI_REPO", "")
    if not repo:
        try:
            repo = gh("repo", "view", "--json", "nameWithOwner",
                      "-q", ".nameWithOwner").strip()
        except (RuntimeError, OSError, subprocess.SubprocessError):
            repo = ""
    return repo if re.fullmatch(r"[\w.-]+/[\w.-]+", repo) else ""


FAIL_RE = re.compile(r"(^|\s)(FAIL|not ok)|##\[error\]|Error:|exit code [1-9]")
FAIL_LINES = 20


def cap_tail(text):
    """Up to FAIL_LINES matching lines from the whole log, then the last
    TAIL_LINES lines; the tail wins the TAIL_BYTES cap (whole characters).
    gh prefixes each line with "job<TAB>step<TAB>", hence the (^|\\s)."""
    all_lines = text.splitlines()
    tail = all_lines[-TAIL_LINES:]
    head = [l for l in all_lines[:len(all_lines) - len(tail)]
            if FAIL_RE.search(l)][:FAIL_LINES]
    tb = "\n".join(tail).encode("utf-8", "replace")[-TAIL_BYTES:]
    room = TAIL_BYTES - len(tb)
    hb = ("\n".join(head) + "\n").encode("utf-8", "replace")[:max(room, 0)] \
        if head else b""
    return (hb + tb).decode("utf-8", "ignore")


def write_atomic(path, text):
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def load_seen(path):
    """(list of ids, existed). A corrupt file counts as missing data: error."""
    if not os.path.exists(path):
        return [], False
    with open(path, encoding="utf-8") as f:
        v = json.load(f)
    if not isinstance(v, list):
        raise ValueError("seen.json is not a list")
    return v, True


def entry(repo, run):
    rid = run["id"]
    jobs = json.loads(gh("api", f"repos/{repo}/actions/runs/{rid}/jobs"))
    failed = [j.get("name", "") for j in jobs.get("jobs", [])
              if j.get("conclusion") == "failure"]
    try:
        tail = cap_tail(gh("run", "view", str(rid), "--log-failed", "-R", repo))
    except RuntimeError as e:   # logs expire or are not ready: keep the entry
        tail = f"(no log: {e})"
    return {"run_id": rid, "workflow": run.get("name", ""),
            "branch": run.get("head_branch", ""), "sha": run.get("head_sha", ""),
            "event": run.get("event", ""), "created_at": run.get("created_at", ""),
            "url": run.get("html_url", ""), "failed_jobs": failed,
            "log_tail": tail, "triaged": False}


def main():
    sd = state_dir()
    if os.path.exists(os.path.join(sd, "STOP-ALL")):
        log("STOP-ALL set: nothing to do")
        return 0
    repo = resolve_repo()
    if not repo:
        log("no repo: set CI_REPO=OWNER/NAME or run in a checkout gh knows")
        return 2
    d = os.path.join(sd, "roles", "ci")
    seen_p, inbox_p = os.path.join(d, "seen.json"), os.path.join(d, "inbox.jsonl")
    try:
        seen, existed = load_seen(seen_p)
        runs = json.loads(gh("api", f"repos/{repo}/actions/runs", "-X", "GET",
                             "-f", "status=failure", "-f", "per_page=50")
                          ).get("workflow_runs", [])
        # oldest first, so the inbox and the cap keep time order
        runs.sort(key=lambda r: (r.get("created_at", ""), r["id"]))
        new = [r for r in runs if r["id"] not in set(seen)]
        lines = [] if not existed else [
            json.dumps(entry(repo, r), ensure_ascii=True) for r in new]
    except (RuntimeError, OSError, ValueError, KeyError, TypeError,
            subprocess.SubprocessError) as e:
        log(f"error, state unchanged: {e}")
        return 0
    os.makedirs(d, exist_ok=True)
    if lines:   # inbox first: a crash between the two means a retry, not a loss
        with open(inbox_p, "a", encoding="utf-8") as f:
            f.write("".join(x + "\n" for x in lines))
    if new or not existed:
        write_atomic(seen_p, json.dumps(
            (seen + [r["id"] for r in new])[-SEEN_CAP:]))
    log(f"{len(runs)} failed run(s), {len(new)} new"
        + ("" if existed else " (first run: marked seen, inbox untouched)"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
