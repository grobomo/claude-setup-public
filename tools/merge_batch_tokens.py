"""merge_batch_tokens: which PRs a live batch token names (#1462,
phase 2a of wiki/plans/batch-merge-train.md).

build-merge-batch writes STATE_DIR/merge-batch/M12.json. A token is
live while its base equals the current origin/main AND it is under
2 h old (whichever ends first). The merge sweep skips every PR named
in a live token: it must not update-branch or merge a PR the batch
carries.

  live_prs(main_sha, state_dir, now=None)  -> set of PR numbers (int)
  main_sha None (unknown): age alone decides (fail toward not merging)

Shell: python3 -I tools/merge_batch_tokens.py [MAIN_SHA] prints
"N M12" lines, one per live PR (STATE_DIR env, as the other tools).
"""
import glob
import json
import os
import sys
import time

MAX_AGE = 2 * 3600


def state_dir():
    return os.environ.get("STATE_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.expanduser(
            "~/.local/state"), "claude-setup")


def live(main_sha, sdir, now=None):
    """[(pr number, token name like M12)] for every live token."""
    now = time.time() if now is None else now
    out = []
    pat = os.path.join(glob.escape(sdir), "merge-batch", "*.json")
    for p in sorted(glob.glob(pat)):
        try:
            if now - os.path.getmtime(p) >= MAX_AGE:
                continue
            with open(p, encoding="utf-8") as f:
                tok = json.load(f)
            if main_sha and tok.get("base") != main_sha:
                continue
            for e in tok.get("prs") or []:
                out.append((int(e["n"]), os.path.basename(p)[:-5]))
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            continue  # a broken token names nothing
    return out


def live_prs(main_sha, sdir, now=None):
    return {n for n, _ in live(main_sha, sdir, now)}


if __name__ == "__main__":
    for n, m in live(sys.argv[1] if len(sys.argv) > 1 else None,
                     state_dir()):
        print(n, m)
