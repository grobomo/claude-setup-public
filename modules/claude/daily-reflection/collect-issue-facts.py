#!/usr/bin/env python3
"""Stage 1 of the daily reflection (#206): facts about issues.

No model: counts per type label, cards closed and reopened in the
window, and the median hours a card spent in each board column
(from the Project's status-change events). Plan:
wiki/plans/daily-reflection.md

Usage: collect-issue-facts.py OWNER/REPO [--days N] [--json]
Prints markdown: one self-labelled line of 20+ chars per fact. Exit 0 ok, 2 error.
Env GH: path of gh (default: gh on PATH).
"""
import datetime, json, os, re, statistics, subprocess, sys

TYPES = ("ux", "process", "infra", "research", "bug")
QUERY = """query($o:String!,$n:String!,$c:String){
 repository(owner:$o,name:$n){issues(first:100,after:$c){
  pageInfo{hasNextPage endCursor}
  nodes{number title state createdAt closedAt body
   labels(first:20){nodes{name}}
   timelineItems(last:100,itemTypes:[REOPENED_EVENT,
    PROJECT_V2_ITEM_STATUS_CHANGED_EVENT]){nodes{__typename
    ... on ReopenedEvent{createdAt}
    ... on ProjectV2ItemStatusChangedEvent{createdAt
     previousStatus status}}}}}}}"""


def ts(s):
    return datetime.datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ").replace(
        tzinfo=datetime.timezone.utc)


def fetch(repo, gh="gh"):
    """All issues of REPO as GraphQL nodes (pages of 100)."""
    o, n = repo.split("/", 1)
    out, cur = [], None
    while True:
        cmd = [gh, "api", "graphql", "-f", "query=" + QUERY,
               "-f", "o=" + o, "-f", "n=" + n]
        if cur:
            cmd += ["-f", "c=" + cur]
        r = subprocess.run(cmd, capture_output=True, text=True,
                           timeout=120, check=True)
        page = json.loads(r.stdout)["data"]["repository"]["issues"]
        out += page["nodes"]
        if not page["pageInfo"]["hasNextPage"]:
            return out
        cur = page["pageInfo"]["endCursor"]


def kind(issue):
    names = [x["name"] for x in issue["labels"]["nodes"]]
    t = [x for x in TYPES if x in names]
    return t[0] if t else "none"


TAG = re.compile(r"\s*(\[[^\]\n]{1,40}\])")


def opener(issue):
    """Speaker tag from the body's first line ([L4 router], [user]),
    else "untagged" (#2086)."""
    m = TAG.match((issue.get("body") or "").lstrip("\n").split("\n")[0])
    return m.group(1) if m else "untagged"


def facts(issues, now, days=1):
    """Pure: issue nodes -> dict of facts for the last DAYS."""
    since = now - datetime.timedelta(days=days)
    counts = {t: {"open": 0, "new": 0, "closed": 0}
              for t in TYPES + ("none",)}
    reopened, unlabelled, col, ops = [], [], {}, {}
    vexit, vunk, vknown = 0, 0, []  # #3260: Verify exits, start unknown
    for i in issues:
        o = ops.setdefault(opener(i), {"open": 0, "new": 0, "closed": 0})
        o["open"] += i["state"] == "OPEN"
        o["new"] += ts(i["createdAt"]) >= since
        o["closed"] += bool(i["closedAt"]) and ts(i["closedAt"]) >= since
        k = kind(i)
        c = counts[k]
        c["open"] += i["state"] == "OPEN"
        c["new"] += ts(i["createdAt"]) >= since
        c["closed"] += bool(i["closedAt"]) and ts(i["closedAt"]) >= since
        if k == "none" and i["state"] == "OPEN":
            unlabelled.append(i["number"])
        ev = i["timelineItems"]["nodes"]
        if any(e["__typename"] == "ReopenedEvent"
               and ts(e["createdAt"]) >= since for e in ev):
            reopened.append(i["number"])
        moves = sorted((e for e in ev if e["__typename"]
                        == "ProjectV2ItemStatusChangedEvent"),
                       key=lambda e: e["createdAt"])
        start = ts(i["createdAt"])
        first = True  # no earlier move seen: only createdAt to measure from
        for e in moves:
            t = ts(e["createdAt"])
            if t >= since and e.get("previousStatus"):
                h = (t - start).total_seconds() / 3600
                col.setdefault(e["previousStatus"], []).append(h)
                if e["previousStatus"] == "Verify":
                    vexit += 1
                    if first:
                        vunk += 1
                    else:
                        vknown.append(h)
            start, first = t, False
    hours = {s: round(statistics.median(v), 1)
             for s, v in sorted(col.items())}
    moved = {s: len(v) for s, v in col.items()}
    return {"days": days, "counts": counts, "reopened": reopened,
            "unlabelled": unlabelled, "median_hours": hours,
            "moves": moved, "openers": ops,
            "verify": {"exits": vexit, "unknown": vunk,
                       "median_known": round(statistics.median(vknown), 1)
                       if vknown else None}}


def markdown(f):
    """#2406: no code fences, and every line is 20+ chars with its own
    label, so the facts-only fallback (one bullet per line) is a set of
    whole-line copies the claim gate proves without a model."""
    d = f["days"]
    out = [f"Facts, last {d} day(s)"]
    for t, c in f["counts"].items():
        if t == "none" and not any(c.values()):
            continue
        out.append(f"Type {t}: open {c['open']}, new {c['new']}, "
                   f"closed {c['closed']}")
    for s, h in f["median_hours"].items():
        out.append(f"Median hours in {s}: {h} ({f['moves'][s]} moves)")
    v = f["verify"]
    if v["exits"]:
        mk = v["median_known"]
        out.append(f"Verify exits: {v['exits']}, start unknown {v['unknown']}")
        out.append("Median hours in Verify, start known only: "
                   + (f"{mk} ({v['exits'] - v['unknown']} moves)"
                      if mk is not None else "none"))
    ops = f["openers"]
    top = sorted(ops.items(), key=lambda kv: (-kv[1]["new"],
                 -kv[1]["closed"], kv[0]))
    top = [kv for kv in top if kv[1]["new"] or kv[1]["closed"]][:8]
    total = sum(o["new"] for o in ops.values())
    named = total - ops.get("untagged", {}).get("new", 0)
    out.append(f"New issues under a named opener: {named} of {total}")
    for name, c in top:
        out.append(f"Opener {name}: new {c['new']}, "
                   f"closed {c['closed']}, open {c['open']}")
    out.append(f"Reopened in the last {d} day(s): "
               + (", ".join(f"#{n}" for n in f["reopened"]) or "none"))
    if f["unlabelled"]:
        out.append("Open cards with no type label: " + ", ".join(
            f"#{n}" for n in f["unlabelled"]))
    return "\n".join(out)


def main(argv, fetcher=fetch, now=None):
    args = list(argv)
    as_json = "--json" in args
    if as_json:
        args.remove("--json")
    days = 1
    if "--days" in args:
        i = args.index("--days")
        try:
            days = int(args[i + 1])
        except (IndexError, ValueError):
            print("--days needs a number", file=sys.stderr)
            return 2
        del args[i:i + 2]
    if len(args) != 1 or "/" not in args[0]:
        print(next(x for x in __doc__.splitlines()
                   if x.startswith("Usage")), file=sys.stderr)
        return 2
    try:
        issues = fetcher(args[0])
    except (subprocess.SubprocessError, OSError, KeyError,
            ValueError) as e:
        print(f"fetch failed: {e}", file=sys.stderr)
        return 2
    f = facts(issues, now or datetime.datetime.now(
        datetime.timezone.utc), days)
    print(json.dumps(f, indent=1) if as_json else markdown(f))
    return 0


if __name__ == "__main__":
    gh = os.environ.get("GH", "gh")
    sys.exit(main(sys.argv[1:], lambda r: fetch(r, gh)))
