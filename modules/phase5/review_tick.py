"""One tick of the review shadow (#2163, part of #1728).

Plan: wiki/plans/rebuild-phase-5.md, "Shadow compares" and step 10.
tick(...) does nothing unless the switch for "review" reads `shadow`:
no gh call, no hub call. In shadow it
  1. reads open PRs through gh (GET only: `pr list`, `pr view`): head sha,
     tier S (tools/check-protected-paths on the PR's files), CI-green time,
     and the manager's reviews with the commit each was made on;
  2. reads the hub verdicts for each head sha (GET /verdicts?sha=);
  3. review_shadow.compare gives rows; each goes to the hub journal once
     (key shadow-review-PR-SHA).
Matching is by (pr, sha), never by PR number alone.
Never writes to GitHub, the board or the secretary DB. gh_json refuses any
command that is not `pr list` or `pr view`.
Env: PHASE5_PR_REPO (OWNER/NAME, required: every gh call gets -R, because
the unit runs in the home dir, not in a git checkout);
PHASE5_MANAGER_LOGIN (only that account's reviews count; unset = all).
"""
import calendar
import importlib.util
import json
import os
import subprocess
import sys
import time
import urllib.parse

_HERE = os.path.dirname(os.path.abspath(__file__))
CHECKER = os.path.join(_HERE, "..", "..", "tools", "check-protected-paths")
READ_ONLY = (("pr", "list"), ("pr", "view"))


def _load(name, f):
    s = importlib.util.spec_from_file_location(name, os.path.join(_HERE, f))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


live = _load("replies_live", "replies_live.py")
rs = _load("review_shadow", "review_shadow.py")
ledger = rs.ledger


def _epoch(iso):
    return calendar.timegm(time.strptime(iso, "%Y-%m-%dT%H:%M:%SZ"))


def gh_json(args, repo):
    """Run a read-only gh command; JSON out. Anything else is refused."""
    if tuple(args[:2]) not in READ_ONLY:
        raise ValueError("gh: only pr list / pr view are allowed: %r" % (args[:2],))
    if not repo:
        raise ValueError("gh: repo (-R) is required")
    cmd = ["gh"] + list(args[:2]) + ["-R", repo] + list(args[2:])
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        raise RuntimeError("gh failed: %s" % r.stderr.strip()[:200])
    return json.loads(r.stdout or "null")


def is_tier_s(files):
    """Tier S = the checker exits 1. Any other failure counts as not S here
    (a shadow only skips an item; nothing is merged on this)."""
    if not files:
        return False
    r = subprocess.run([CHECKER], input="\n".join(files) + "\n",
                       capture_output=True, text=True)
    return r.returncode == 1


def ci_green_at(checks):
    """Epoch the last check finished when all are green, else None."""
    if not checks:
        return None
    last = 0
    for c in checks:
        if (c.get("conclusion") or c.get("state")) not in ("SUCCESS", "NEUTRAL", "SKIPPED"):
            return None
        t = c.get("completedAt") or c.get("startedAt")
        if not t or t.startswith("0001"):
            return None
        last = max(last, _epoch(t))
    return last


def review_answers(pr, reviews, login=None):
    """Manager reviews as review_shadow inputs; the commit is part of each."""
    out = []
    for r in reviews or []:
        if login and (r.get("author") or {}).get("login") != login:
            continue
        v = {"APPROVED": "ok", "CHANGES_REQUESTED": "changes"}.get(r.get("state"))
        if v is None or not (r.get("commit") or {}).get("oid") or not r.get("submittedAt"):
            continue
        out.append({"pr": pr, "sha": r["commit"]["oid"], "verdict": v,
                    "at": _epoch(r["submittedAt"])})
    return out


def read_github(login=None, gh=gh_json, repo=None):
    """(prs, reviews) for the open PRs. GET only."""
    prs, reviews = [], []
    for p in gh(["pr", "list", "--state", "open", "--limit", "100", "--json", "number"], repo) or []:
        n = p["number"]
        d = gh(["pr", "view", str(n), "--json",
                "headRefOid,files,reviews,statusCheckRollup"], repo) or {}
        sha = d.get("headRefOid")
        if not sha:
            continue
        prs.append({"pr": n, "sha": sha,
                    "tier": "S" if is_tier_s([f["path"] for f in d.get("files") or []]) else "",
                    "ci_green_at": ci_green_at(d.get("statusCheckRollup"))})
        reviews += review_answers(n, d.get("reviews"), login)
    return prs, reviews


def read_verdicts(hub, prs):
    """Hub verdicts for each tier S head sha (GET), as review_shadow inputs."""
    out = []
    for p in prs:
        if p["tier"] != "S":
            continue
        st, body = hub.get("/verdicts?sha=" + urllib.parse.quote(p["sha"], safe=""))
        if st != 200:
            raise RuntimeError("hub refused GET /verdicts: %s" % st)
        for v in body.get("verdicts") or []:
            a = {"approve": "ok", "reject": "changes"}.get(v.get("verdict"))
            if a and v.get("sha") == p["sha"]:
                out.append({"pr": p["pr"], "sha": p["sha"], "verdict": a, "at": v.get("at", 0)})
    return out


def tick(hub, now, state=None, gh=gh_json, login=None, repo=None):
    """Returns the rows newly written ([] when the switch is not shadow)."""
    if live.cutover.get(rs.PAIR, state) != "shadow":
        return []
    prs, reviews = read_github(login, gh, repo)
    rows = rs.compare(prs, read_verdicts(hub, prs), reviews, now)
    new = []
    for r in rows:
        pr, sha = r["key"].split("@", 1)
        st, _ = hub.post("/journal", ledger.to_journal(r), key="shadow-review-%s-%s" % (pr, sha))
        if st not in (200, 201):
            raise RuntimeError("hub refused the ledger row: %s" % st)
        if st == 201:
            new.append(r)
    return new


def main():
    repo = os.environ.get("PHASE5_PR_REPO")
    if not repo:
        print("review shadow tick: PHASE5_PR_REPO (OWNER/NAME) is not set; "
              "add it to phase5-shadow.env", file=sys.stderr)
        return 2
    if live.cutover.get(rs.PAIR) != "shadow":
        return 0
    hub = live.HubClient(os.environ["HUB_SOCKET"], token="review-shadow")
    rows = tick(hub, int(time.time()), login=os.environ.get("PHASE5_MANAGER_LOGIN"), repo=repo)
    print("review shadow tick: %d new ledger rows" % len(rows))
    return 0


if __name__ == "__main__":
    sys.exit(main())
