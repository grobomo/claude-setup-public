"""merge_priority: the batch train's priority hold (#1549, P0 #1420).

Serial merges move main about every 8 min, so a batch whose CI is longer
was rebuilt on every new base and never merged. The sweep writes STATE_DIR/merge-batch/PRIORITY:
{"prs": [...], "files": [...], "since": epoch}.
From #1590 the sweep also writes it with files ["*"] at every batch
build: while a batch is in flight no serial merge moves main (decision
decision 0137; see wiki/decisions). While it exists and is
younger than MAX_AGE (45 min), hand-merge-pr and the sweep's single-PR
merge wait for any PR whose files overlap "files" (a PR in "prs" is the
batch itself and is not held). The sweep removes it when the batch lands
or fails; one older than MAX_AGE is ignored and removed (no deadlock).
"""
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
import atomic_write  # noqa: E402

ALL = "*"  # #1590: "files" value that holds every serial merge
MAX_AGE = 45 * 60


def _path(state_dir):
    return os.path.join(state_dir, "merge-batch", "PRIORITY")


def clear(state_dir):
    try:
        os.unlink(_path(state_dir))
    except OSError:
        pass


def read(state_dir, now=None, log=None):
    """The live PRIORITY dict, or None (missing, malformed or expired:
    the last two are removed)."""
    try:
        with open(_path(state_dir), encoding="utf-8") as f:
            p = json.load(f)
        since = float(p["since"])
        prs, files = [int(n) for n in p["prs"]], list(p["files"])
    except OSError:
        return None
    except (ValueError, KeyError, TypeError):
        clear(state_dir)
        return None
    age = (time.time() if now is None else now) - since
    if age > MAX_AGE:
        if log:
            log(f"batch: PRIORITY for {prs} is {int(age // 60)} min old,"
                " dropped")
        clear(state_dir)
        return None
    return {"prs": prs, "files": files, "since": since}


def write(state_dir, prs, files, now=None):
    os.makedirs(os.path.dirname(_path(state_dir)), mode=0o700, exist_ok=True)
    atomic_write.write_atomic(_path(state_dir), json.dumps(
        {"prs": sorted(int(n) for n in prs), "files": sorted(files),
         "since": time.time() if now is None else now}))


def waits_for(state_dir, n, files_fn, log=None):
    """Text 'waits for batch [..]' if PR n must wait, else None.
    files_fn() -> set of the PR's files, or None when unreadable (then
    it waits: fail closed, the hold is short). ALL in "files" (#1590,
    single merger): every PR outside "prs" waits, no file lookup."""
    p = read(state_dir, log=log)
    if not p or int(n) in p["prs"]:
        return None
    if ALL in p["files"]:
        return f"waits for batch {p['prs']} in flight (single merger)"
    files = files_fn()
    if files is not None and not files & set(p["files"]):
        return None
    return f"waits for batch {p['prs']} (priority hold, retry later)"
