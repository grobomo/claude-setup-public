#!/usr/bin/env python3
"""Format the fleet busy fact for show-session-facts.sh (#1484).

Usage: fleet-busy-fact.py CACHE_FILE
CACHE_FILE holds `measure-worker-busy --hours 3 --json --causes`
output, or "ERR reason" when the run failed. Prints 1-2 lines:
the busy share per worker and the average over readable workers,
plus a Rule line when the average is under LOW (60%). A worker
that cannot be read shows "?" and is left out of the average;
nothing readable is "unreadable (reason)", never 0.
"""
import json
import sys

LOW = 60
# not idle causes: "busy" is busy minutes, "no-data" is no action
NOT_IDLE = ("busy", "no-data")


def short(w):
    return w.replace("claude", "c")


def fact(text):
    text = text.strip()
    if text.startswith("ERR"):
        why = text[3:].strip().splitlines()
        return ["- Fleet busy: unreadable (%s)"
                % ((why[-1] if why else "") or "no answer")[:80]
                .encode("ascii", "replace").decode()]
    try:
        rows = json.loads(text)
        assert isinstance(rows, list)
    except (ValueError, AssertionError):
        return ["- Fleet busy: unreadable (bad output)"]
    parts, vals, cz = [], [], {}
    for r in rows:
        if r.get("unreadable") or not isinstance(r.get("busy"), int):
            parts.append(short(str(r.get("worker"))) + " ?")
            continue
        parts.append("%s %d" % (short(str(r["worker"])), r["busy"]))
        vals.append(r["busy"])
        for k, v in (r.get("causes") or {}).items():
            if k in NOT_IDLE:
                continue
            cz[k] = cz.get(k, 0) + v
    if not vals:
        return ["- Fleet busy: unreadable (no worker readable)"]
    avg = round(sum(vals) / len(vals))
    out = ["- Fleet busy 3h: %s (avg %d%%)" % (" ".join(parts), avg)]
    p0 = [r["p0busy"] for r in rows if isinstance(r.get("p0busy"), int) and isinstance(r.get("busy"), int)]
    if p0:  # #4453: time on P0 cards, next to busy
        out.append("- P0 busy 3h: %s (avg %d%%)" % (" ".join(
            "%s %d" % (short(str(r["worker"])), r["p0busy"]) for r in rows
            if isinstance(r.get("p0busy"), int)), round(sum(p0) / len(p0))))
    if avg < LOW:
        top = ""
        if cz:
            k = max(cz, key=cz.get)
            top = "; top: %s %dm" % (k[:30], cz[k])
        out.append("  Rule: fleet under %d%% busy: fix the top idle cause"
                   " first (run measure-worker-busy --causes)%s" % (LOW, top))
    return out


if __name__ == "__main__":
    try:
        with open(sys.argv[1], encoding="utf-8") as f:
            t = f.read()
    except OSError as e:
        t = "ERR " + e.__class__.__name__
    print("\n".join(fact(t)))
