#!/usr/bin/env python3
"""One SessionStart facts line about the planner (card 3350 of #1728).
usage: planner-facts.py STATE_DIR CARDS_CACHE
Prints: - Planner 24h: P0 cards N (planner P, manager M, adopted A); fast path S of M keys 24h
(#4759: S = sum of "spec" over posted tick rows, M = their keys); delegate
open D (oldest Xm); last tick RESULT at HH:MM TZ
Sources: STATE_DIR/claude-work.log ('split: #1728 by W: #A' lines under 24 h
old name the cards filed) with CARDS_CACHE (the board's cards-v2.json, open or
closed): planner = title names a key of a planner-ticks.jsonl row, manager =
the others, N = both,
STATE_DIR/route-adopted.jsonl (rows {"t"}: adopted in the last 24 h),
delegate.jsonl (tools/delegate rows {"key", "t", "text", "evidence"}: a line is
open while no card in CARDS_CACHE, open or closed, names its key in the title),
planner-ticks.jsonl (start-planner-run rows {"t", "result", ...}: the newest;
read from $PLANNER_STATE_DIR, else ~/.local/state/planner-run, the writer's
default; not from STATE_DIR).
A missing or unreadable file shows "unknown" for its part. Never fails:
any error prints the line with unknown parts and exits 0."""
import json, os, re, sys, time


def planner_dir():
    return os.environ.get("PLANNER_STATE_DIR") or os.path.expanduser("~/.local/state/planner-run")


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
        nums = set()
        try:
            with open(os.path.join(sd, "claude-work.log"), encoding="utf-8", errors="replace") as f:
                for ln in f:
                    m = re.match(r"(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d) split: #1728 by [^:]*: (.*)", ln)
                    if m and now - time.mktime(time.strptime(m.group(1), "%Y-%m-%d %H:%M:%S")) <= 86400:
                        nums.update(int(x) for x in re.findall(r"#(\d+)", m.group(2)))
        except OSError:
            pass
        keys = set()
        for r in part(lambda: rows(os.path.join(planner_dir(), "planner-ticks.jsonl"))) or []:
            keys.update(k for k in r.get("keys") or [] if isinstance(k, str) and k)
        mine = [c for c in items if c.get("number") in nums]
        pl = sum(1 for c in mine if any(k in str(c.get("title") or "") for k in keys))
        return "P0 cards %d (planner %d, manager %d" % (len(mine), pl, len(mine) - pl)

    def adopted():
        return str(sum(1 for r in rows(os.path.join(sd, "route-adopted.jsonl")) if now - r["t"] <= 86400))

    def fast():  # #4759: tick rows' "spec" = fast-path items posted
        rs = [r for r in rows(os.path.join(planner_dir(), "planner-ticks.jsonl"))
              if now - r["t"] <= 86400]
        n = sum(len(r.get("keys") or []) for r in rs if r.get("result") == "posted")
        sp = sum(int(r.get("spec") or 0) for r in rs if r.get("result") == "posted")
        return "fast path %d of %d keys 24h" % (sp, n)

    def delegate():
        with open(cache, encoding="utf-8") as f:
            titles = [str(c.get("title") or "") for c in json.load(f)["items"]]
        op = [r["t"] for r in rows(os.path.join(sd, "delegate.jsonl"))
              if not any(str(r.get("key") or "\0") in t for t in titles)]
        return "%d%s" % (len(op), " (oldest %dm)" % ((now - min(op)) // 60) if op else "")

    def tick():
        r = max(rows(os.path.join(planner_dir(), "planner-ticks.jsonl")), key=lambda r: r["t"])
        out = "%s at %s" % (str(r.get("result") or "unknown")[:20],
                            time.strftime("%H:%M %Z", time.localtime(r["t"])))
        ref = r.get("refused")  # #4588: dropped key -> gate reason lines
        if isinstance(ref, dict) and ref:
            out += "; refused " + ", ".join(
                "%s (%s)" % (str(k)[:40], str((v or [""])[0] if isinstance(v, list) else v)[:120])
                for k, v in ref.items())
        return out

    c, a, d, k = part(cards), part(adopted), part(delegate), part(tick)
    f = part(fast)
    c = c or "P0 cards unknown (planner unknown, manager unknown"
    print("- Planner 24h: %s, adopted %s); %s; delegate open %s; last tick %s" % (
        c, a or "unknown", f or "fast path unknown", d or "unknown", k or "unknown"))


try:
    main(sys.argv[1], sys.argv[2])
except Exception:
    print("- Planner 24h: unknown")
sys.exit(0)
