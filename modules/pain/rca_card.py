"""RCA card request (#1794, Phase 3 step 6). Stdlib only.

usage (library): check(call, fingerprint, now=None, enabled=None, gh=None) -> "none" | "requested" | "exists"

A fingerprint with 3 or more cases in 7 days (distinct cases from GET /cases;
signals merged inside one case do not count) gets one RCA card request, once
per fingerprint per 7 days. A case of the fingerprint that is not closed and has been open longer than twice
the deadline_min of its kind in catalog.json (env PAIN_CATALOG overrides the path)
gets the same request, so one long-open case (idle_with_work) need not wait for
three. A kind with no deadline_min keeps only the 3-cases rule. The request is a hub message to "pain.rca" (type
`rca.request`), written before anything else, so a crash or a second responder
cannot make two.
Live kinds (#3675, decision 0253): env PAIN_RCA_LIVE_KINDS, comma-separated kind
names, default idle_with_work (set but empty: none). A request for a live kind also
calls gh(title, body); any other kind stays a dry run (hub message with dry_run
true, no gh call). The flag PAIN_RCA_CARD=1 (or enabled=True) makes every kind
live; enabled=False makes none. The default gh is `board add` (env BOARD). A
dry-run record does not block the live one.
Called live every tick by the clock user job pain-rca-check (#3516, decision 0245).
"""
import json, os, subprocess

TO = "pain.rca"
WINDOW, NEEDED = 7 * 86400, 3
DEFAULT_LIVE_KINDS = "idle_with_work"


def is_live(kind, enabled=None):
    """enabled True/False wins; None: PAIN_RCA_CARD=1 (all kinds) or kind in PAIN_RCA_LIVE_KINDS."""
    if enabled is not None:
        return enabled
    if os.environ.get("PAIN_RCA_CARD") == "1":
        return True
    kinds = os.environ.get("PAIN_RCA_LIVE_KINDS", DEFAULT_LIVE_KINDS)
    return kind in [k.strip() for k in kinds.split(",") if k.strip()]


def default_gh(title, body):
    """#1854: a new card through `board add` (not raw gh), so it is on the board."""
    board = os.environ.get("BOARD") or "board"
    subprocess.run([board, "add", "Queued", title, body], check=True, timeout=120)


def long_open(cases, now):
    """Not-closed cases open for more than 2 x the catalog deadline_min of their kind."""
    path = os.environ.get("PAIN_CATALOG") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "catalog.json")
    try:
        with open(path) as f:
            kinds = json.load(f)["kinds"]
    except (OSError, ValueError, KeyError):
        return []
    out = []
    for c in cases:
        dl = (kinds.get(c["kind"]) or {}).get("deadline_min")
        if dl and c.get("state") != "closed" and now - c["opened_at"] > 2 * 60 * dl:
            out.append(c)
    return out


def check(call, fingerprint, now=None, enabled=None, gh=default_gh):
    if now is None:
        now = call("GET", "/time", None)[1]["now"]
    st, out = call("GET", "/cases", None)
    allfp = sorted((c for c in out["cases"] if c.get("fingerprint") == fingerprint),
                   key=lambda c: (c["opened_at"], c["id"]))
    mine = [c for c in allfp if c["opened_at"] >= now - WINDOW]
    old = long_open(allfp, now)  # #3623: a case open over 7 days is long-open too
    if len(mine) < NEEDED and not old:
        return "none"
    if len(mine) < NEEDED:
        mine = old
    enabled = is_live(mine[0]["kind"], enabled)
    st, led = call("GET", "/messages?to=" + TO, None)
    for m in led["messages"]:
        b = json.loads(m["body"])
        # a live record always blocks; a dry-run record blocks only while still in dry run
        if b["fingerprint"] == fingerprint and m["at"] >= now - WINDOW and not (enabled and b["dry_run"]):
            return "exists"
    body = {"fingerprint": fingerprint, "kind": mine[0]["kind"], "cases": [c["id"] for c in mine], "dry_run": not enabled}
    st, _ = call("POST", "/messages", {"to": TO, "type": "rca.request", "body": json.dumps(body)})
    if st != 201:
        raise OSError("rca request write failed: %s" % st)
    if enabled:
        gh("RCA: %s repeated %d times in 7 days" % (mine[0]["kind"], len(mine)) if len(mine) >= NEEDED
           else "RCA: %s case open over twice its deadline" % mine[0]["kind"],
           "Cases: %s. Fingerprint: %s. Opened by pain responder (#1794)." % (", ".join(body["cases"]), fingerprint))
    return "requested"
