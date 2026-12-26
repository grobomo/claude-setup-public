#!/usr/bin/env python3
"""One SessionStart facts line about the planner (card 3350 of #1728).
usage: planner-facts.py STATE_DIR CARDS_CACHE
Prints: - Planner 24h: P0 cards N (planner P, manager M, adopted A); delegate
open D (oldest Xm); last tick RESULT at HH:MM TZ
Sources: CARDS_CACHE (the board's cards-v2.json: open cards labelled
p0-of-1728; manager = also labelled manager, planner = the others, N = both),
STATE_DIR/route-adopted.jsonl (rows {"t"}: adopted in the last 24 h),
delegate.jsonl (tools/delegate rows {"key", "t", "text", "evidence"}: a line is
open while no card in CARDS_CACHE, open or closed, names its key in the title),
planner-ticks.jsonl (start-planner-run rows {"t", "result", ...}: the newest;
read from $PLANNER_STATE_DIR, else ~/.local/state/planner-run, the writer's
default; not from STATE_DIR).
A missing or unreadable file shows "unknown" for its part. Never fails:
any error prints the line with unknown parts and exits 0."""
import json, os, sys, time


def rows(path):
    out = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for ln in f:
            try:
                r = json.loads(ln)
            except ValueError:
                continue
            t = r.get("t") if isinstance(r, dict) else None
            if isinstance(t, (int, float)) and not isinstance(t, bool):
                out.append(r)
    return out


def part(fn):
    try:
        return fn()
    except Exception:
        return None


def main(sd, cache):
    now = time.time()

    def cards():
        with open(cache, encoding="utf-8") as f:
            items = json.load(f)["items"]
        def names(c):
            return [x.get("name") if isinstance(x, dict) else x for x in c.get("labels") or []]
        p0 = [c for c in items if c.get("state") == "OPEN" and "p0-of-1728" in names(c)]
        mgr = sum(1 for c in p0 if "manager" in names(c))
        return "P0 cards %d (planner %d, manager %d" % (len(p0), len(p0) - mgr, mgr)

    def adopted():
        return str(sum(1 for r in rows(os.path.join(sd, "route-adopted.jsonl")) if now - r["t"] <= 86400))

    def delegate():
        with open(cache, encoding="utf-8") as f:
            titles = [str(c.get("title") or "") for c in json.load(f)["items"]]
        op = [r["t"] for r in rows(os.path.join(sd, "delegate.jsonl"))
              if not any(str(r.get("key") or "\0") in t for t in titles)]
        return "%d%s" % (len(op), " (oldest %dm)" % ((now - min(op)) // 60) if op else "")

    def tick():
        pd = os.environ.get("PLANNER_STATE_DIR") or os.path.expanduser("~/.local/state/planner-run")
        r = max(rows(os.path.join(pd, "planner-ticks.jsonl")), key=lambda r: r["t"])
        return "%s at %s" % (str(r.get("result") or "unknown")[:20],
                             time.strftime("%H:%M %Z", time.localtime(r["t"])))

    c, a, d, k = part(cards), part(adopted), part(delegate), part(tick)
    c = c or "P0 cards unknown (planner unknown, manager unknown"
    print("- Planner 24h: %s, adopted %s); delegate open %s; last tick %s" % (
        c, a or "unknown", d or "unknown", k or "unknown"))


try:
    main(sys.argv[1], sys.argv[2])
except Exception:
    print("- Planner 24h: unknown")
sys.exit(0)
