"""Review new: a clock tick makes one hub reviewer task per worker PR head
(card 3338, part of #1728).

Plan: wiki/plans/rebuild-phase-5.md, step 10. Under review new nothing else
gives the reviewer a task, so tick(...):
  1. does nothing unless the review switch is new or retired (old and
     shadow: no gh call, no hub call);
  2. reads the open PRs through review_tick.gh_json (GET only: pr list,
     pr view);
  3. for each PR whose branch is a worker branch (claude2..9/...) and whose
     CI has started (a non-empty status check rollup): one hub task
     {role reviewer, pr, head, start_by now, due_at now + 60 min}, key
     review-PR-HEAD. A rerun, or a PR whose head did not change, adds none
     (the hub replays the key); a new head is a new key, so a new task.
Never writes to GitHub, the board or the secretary DB.
Env (main): HUB_SOCKET, PHASE5_PR_REPO (OWNER/NAME).
"""
import importlib.util
import os
import re
import sys
import time

_HERE = os.path.dirname(os.path.abspath(__file__))
PAIR = "review"
DUE_AFTER = 60 * 60
WORKER_BRANCH = re.compile(r"claude[2-9]/")  # as modules/claude/daily-reflection/score-manager.py


def _load(name, f):
    s = importlib.util.spec_from_file_location(name, os.path.join(_HERE, f))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


review_tick = _load("review_tick", "review_tick.py")
live = review_tick.live


def worker_heads(repo, gh=review_tick.gh_json):
    """[(pr, head sha)] of open worker PRs with CI started."""
    out = []
    for p in gh(["pr", "list", "--state", "open", "--limit", "100", "--json", "number"], repo) or []:
        d = gh(["pr", "view", str(p["number"]), "--json",
                "headRefOid,headRefName,statusCheckRollup"], repo) or {}
        if (d.get("headRefOid") and WORKER_BRANCH.match(d.get("headRefName") or "")
                and d.get("statusCheckRollup")):
            out.append((p["number"], d["headRefOid"]))
    return out


def review_task(hub, pr, head, now):
    """One reviewer task for (pr, head); the same pair twice gives the same task."""
    payload = {"role": "reviewer", "pr": pr, "head": head,
               "start_by": now, "due_at": now + DUE_AFTER}
    st, task = hub.post("/tasks", {"title": "review PR %d %s" % (pr, head[:8]), "payload": payload},
                        key="review-%d-%s" % (pr, head))
    if st not in (200, 201):
        raise RuntimeError("hub refused the review task of PR %d: %s" % (pr, st))
    return st, task


def tick(hub, now, repo, state=None, gh=review_tick.gh_json):
    """Returns the number of tasks newly made (0 when the switch is not new)."""
    if not live.cutover.is_new(PAIR, state):
        return 0
    made = 0
    for pr, head in worker_heads(repo, gh):
        st, _ = review_task(hub, pr, head, now)
        made += st == 201
    return made


def main():
    repo = os.environ.get("PHASE5_PR_REPO")
    if not repo:
        print("review new tick: PHASE5_PR_REPO (OWNER/NAME) is not set; "
              "add it to phase5-shadow.env", file=sys.stderr)
        return 2
    if not live.cutover.is_new(PAIR):
        return 0
    hub = live.HubClient(os.environ["HUB_SOCKET"])
    n = tick(hub, int(time.time()), repo)
    print("review new tick: %d new reviewer tasks" % n)
    return 0


if __name__ == "__main__":
    sys.exit(main())
