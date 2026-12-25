"""One tick of the review shadow (#2163, part of #1728).

Plan: wiki/plans/rebuild-phase-5.md, "Shadow compares" and step 10.
tick(...) does nothing unless the switch for "review" reads `shadow`:
no gh call, no hub call. In shadow it
  1. reads open PRs and PRs merged or closed in the last 3 h through gh (GET
     only: `pr list`, `pr view`): head sha, tier S
     (tools/check-protected-paths on the PR's files), CI-green time, and the
     manager's answers (#3074), per head sha:
       ok      a file tools/approve-pr wrote, REVIEW_DIR/pr-N-HEAD12.ok
               (at = its mtime; same dir as tools/route-prs);
       changes a PR comment by the owner login (PHASE5_MANAGER_LOGIN) that
               passes the send-back rule of tools/route-prs (copied here,
               a test keeps the strings equal); its sha is the newest PR
               commit committed at or before the comment. "Fixed ..." and a
               bare COMMENTED review give nothing;
     and, the old way, the manager's PR reviews with their commit;
     heads listed in STATE_DIR/review-agent/capped.jsonl (reviewer hit its
     cap) are dropped: no row, not "missing". No file = none capped;
  2. reads the hub verdicts for each head sha (GET /verdicts?sha=);
  3. review_shadow.compare gives rows; each goes to the hub journal once
     (key shadow-review-PR-SHA).
Matching is by (pr, sha), never by PR number alone.
Never writes to GitHub, the board or the secretary DB. gh_json refuses any
command that is not `pr list` or `pr view`.
Env: PHASE5_PR_REPO (OWNER/NAME, required: every gh call gets -R, because
the unit runs in the home dir, not in a git checkout);
PHASE5_MANAGER_LOGIN (required: only that account's reviews and
send-backs count; main exits 2 without it, #3088).
"""
import calendar
import importlib.util
import json
import os
import re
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


# Copy of the send-back rule in tools/route-prs (MARKER, MARKER_LINE,
# PREFIXES, asks); tests/phase5/test_review_tick.py compares the strings.
MARKER = "<!-- manager: changes -->"
MARKER_LINE = re.compile(r"^(\[[^\]]+\] )?" + re.escape(MARKER) + "$")
PREFIXES = ("[claude] review: changes", "[l4 claude] review: changes")
RECENT = 3 * 3600


def asks(body):
    b = (body or "").strip()
    if b.lower().startswith("fixed"):
        return False
    return (b.lower().startswith(PREFIXES) or
            any(MARKER_LINE.match(l.strip()) for l in b.splitlines()))


def review_dir():
    """Same place tools/approve-pr writes (tools/route-prs review_dir)."""
    return os.environ.get("REVIEW_DIR") or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
        "claude-setup", "auto-reviews")


def ok_answer(pr, sha):
    """The .ok file for this head as a review_shadow input, or None."""
    try:
        t = os.path.getmtime(os.path.join(review_dir(), "pr-%s-%s.ok" % (pr, sha[:12])))
    except OSError:
        return None
    return {"pr": pr, "sha": sha, "verdict": "ok", "at": int(t)}


def send_backs(pr, comments, commits, login):
    """Owner comments that ask for changes, each with the newest commit
    committed at or before it. No owner login given: none (a comment is
    not an identity, so we need to know whose it must be)."""
    if not login:
        return []
    cs = sorted((_epoch(c["committedDate"]), c["oid"]) for c in commits or []
                if c.get("oid") and c.get("committedDate"))
    out = []
    for c in comments or []:
        if (c.get("author") or {}).get("login") != login or not asks(c.get("body")):
            continue
        at = _epoch(c["createdAt"])
        before = [oid for t, oid in cs if t <= at]
        if before:
            out.append({"pr": pr, "sha": before[-1], "verdict": "changes", "at": at})
    return out


def state_dir(state=None):
    """STATE_DIR, else the state argument, else (XDG_STATE_HOME or
    ~/.local/state)/claude-setup, like review_dir() (#3088)."""
    return os.environ.get("STATE_DIR") or state or os.path.join(
        os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
        "claude-setup")


def capped_heads(state=None):
    """Head shas the reviewer gave up on (state_dir()/review-agent/
    capped.jsonl, one JSON row per line with a sha). No file = none."""
    d = state_dir(state)
    out = set()
    try:
        with open(os.path.join(d, "review-agent", "capped.jsonl")) as f:
            for line in f:
                try:
                    r = json.loads(line)
                except ValueError:
                    continue
                v = r.get("sha") or r.get("head") if isinstance(r, dict) else None
                if v:
                    out.add(v)
    except OSError:
        pass
    return out


def read_github(login=None, gh=gh_json, repo=None, now=None, state=None):
    """(prs, reviews) for open PRs and those merged or closed in the last
    3 h. GET only."""
    now = int(time.time()) if now is None else now
    capped = capped_heads(state)
    prs, reviews = [], []
    for p in gh(["pr", "list", "--state", "all", "--limit", "100", "--json",
                 "number,state,closedAt"], repo) or []:
        if p.get("state", "OPEN") != "OPEN":
            if not p.get("closedAt") or now - _epoch(p["closedAt"]) > RECENT:
                continue
        n = p["number"]
        d = gh(["pr", "view", str(n), "--json",
                "headRefOid,files,reviews,statusCheckRollup,comments,commits"], repo) or {}
        sha = d.get("headRefOid")
        if not sha or sha in capped:
            continue
        prs.append({"pr": n, "sha": sha,
                    "tier": "S" if is_tier_s([f["path"] for f in d.get("files") or []]) else "",
                    "ci_green_at": ci_green_at(d.get("statusCheckRollup"))})
        reviews += review_answers(n, d.get("reviews"), login)
        reviews += send_backs(n, d.get("comments"), d.get("commits"), login)
        ok = ok_answer(n, sha)
        if ok:
            reviews.append(ok)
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
    prs, reviews = read_github(login, gh, repo, now, state)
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
    login = os.environ.get("PHASE5_MANAGER_LOGIN")
    if not login:
        print("review shadow tick: PHASE5_MANAGER_LOGIN (owner login) is not "
              "set; add it to phase5-shadow.env", file=sys.stderr)
        return 2
    if live.cutover.get(rs.PAIR) != "shadow":
        return 0
    hub = live.HubClient(os.environ["HUB_SOCKET"])
    rows = tick(hub, int(time.time()), login=login, repo=repo)
    print("review shadow tick: %d new ledger rows" % len(rows))
    return 0


if __name__ == "__main__":
    sys.exit(main())
