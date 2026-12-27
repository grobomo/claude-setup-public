"""RCA card request (#1794, Phase 3 step 6). Stdlib only.

usage (library): check(call, fingerprint, now=None, enabled=None, gh=None) -> "none" | "requested" | "exists"

A fingerprint with 3 or more cases in 7 days (distinct cases from GET /cases;
signals merged inside one case do not count) gets one RCA card request, once
per fingerprint per 7 days. The request is a hub message to "pain.rca" (type
`rca.request`), written before anything else, so a crash or a second responder
cannot make two.
Dry run is the default: only the hub message (dry_run true), no gh call. The
flag PAIN_RCA_CARD=1 (or enabled=True) also calls gh(title, body); the default
gh is `board add` (env BOARD). A dry-run record does not block the live one.
Called live every tick by the clock user job pain-rca-check (#3516, decision 0245).
"""
import json, os, subprocess

TO = "pain.rca"
WINDOW, NEEDED = 7 * 86400, 3


def default_gh(title, body):
    """#1854: a new card through `board add` (not raw gh), so it is on the board."""
    board = os.environ.get("BOARD") or "board"
    subprocess.run([board, "add", "Queued", title, body], check=True, timeout=120)


def check(call, fingerprint, now=None, enabled=None, gh=default_gh):
    if enabled is None:
        enabled = os.environ.get("PAIN_RCA_CARD") == "1"
    if now is None:
        now = call("GET", "/time", None)[1]["now"]
    st, out = call("GET", "/cases", None)
    mine = sorted((c for c in out["cases"] if c.get("fingerprint") == fingerprint and c["opened_at"] >= now - WINDOW),
                  key=lambda c: (c["opened_at"], c["id"]))
    if len(mine) < NEEDED:
        return "none"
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
        gh("RCA: %s repeated %d times in 7 days" % (mine[0]["kind"], len(mine)),
           "Cases: %s. Fingerprint: %s. Opened by pain responder (#1794)." % (", ".join(body["cases"]), fingerprint))
    return "requested"
