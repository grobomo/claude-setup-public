"""Shared reader for router-history.jsonl (#916, from #913).

One heartbeat line per router run:
{"time": EPOCH, "workers": {NAME: {"state": STATE}}}.
Used by score-manager.py; tools/report-card-flow (#913) imports
it too (one reader, one 15 min cap).
"""
import json

MAX_GAP = 15 * 60  # a heartbeat counts for at most 15 min


def _beats(lines, since, now, max_gap):
    """[(worker verdicts dict, seconds)] per beat, oldest first."""
    beats = {}
    for line in lines:
        try:
            h = json.loads(line)
            t = int(h["time"])
        except (ValueError, KeyError, TypeError):
            continue
        if since <= t <= now and isinstance(h.get("workers"), dict):
            beats[t] = h["workers"]
    ks = sorted(beats)
    return [(beats[t], min((ks[i + 1] if i + 1 < len(ks) else now) - t, max_gap))
            for i, t in enumerate(ks)]


def worker_states(lines, since, now, max_gap=MAX_GAP):
    """{state: seconds} summed over all workers, time-weighted.
    Each beat lasts until the next one, at most max_gap. The same
    time twice is one beat. Bad lines are skipped."""
    tot = {}
    for workers, gap in _beats(lines, since, now, max_gap):
        for v in workers.values():
            st = v.get("state") if isinstance(v, dict) else str(v)
            tot[st] = tot.get(st, 0) + gap
    return tot


def no_cards_causes(lines, since, now, max_gap=MAX_GAP):
    """#939, #1533: (by, total, seen). by = {cause: seconds}, total = no-cards
    seconds in all, seen = {cause: seconds of beats where the cause appeared}.
    A no-cards worker row may carry "why": {cause: [count, [cards]]} (the
    router, #939). The beat's time is split across its causes by count, so
    by adds up to total. If "A" (none queued) is present the whole beat
    goes to A. A row with no "why" (before #939), or with no usable count,
    goes to "?". seen is the old overlap figure: every cause named in a
    beat gets the whole beat, so seen may add up to more than total."""
    by, seen, total = {}, {}, 0
    for workers, gap in _beats(lines, since, now, max_gap):
        for v in workers.values():
            if not isinstance(v, dict) or v.get("state") != "no-cards":
                continue
            total += gap
            why = v.get("why")
            if not (isinstance(why, dict) and why):
                why = {"?": 0}
            for c in why:
                seen[c] = seen.get(c, 0) + gap
            if "A" in why:
                share = {"A": 1.0}
            else:
                cnt = {c: _count(x) for c, x in why.items()}
                n = sum(cnt.values())
                share = {c: k / n for c, k in cnt.items()}
            for c, f in share.items():
                by[c] = by.get(c, 0) + gap * f
    return by, total, seen


def _count(x):
    """The router's count for one cause; 1 if missing or not a number > 0."""
    k = x[0] if isinstance(x, (list, tuple)) and x else x
    if isinstance(k, bool) or not isinstance(k, (int, float)) or k <= 0:
        return 1
    return k


IDLE_CAP = 10 * 60  # #996: a gap counts for at most 10 min


def empty_queue_idle(lines, since, now, cap=IDLE_CAP):
    """#996: {worker: seconds} a worker sat in "no-cards". For each pair of
    back-to-back entries, a worker "no-cards" in the first gets the gap,
    capped at cap. The last entry has no partner and adds nothing. The
    same time twice is one entry. Bad lines are skipped."""
    beats = {}
    for line in lines:
        try:
            h = json.loads(line)
            t = int(h["time"])
        except (ValueError, KeyError, TypeError):
            continue
        if since <= t <= now and isinstance(h.get("workers"), dict):
            beats[t] = h["workers"]
    ks = sorted(beats)
    out = {}
    for a, b in zip(ks, ks[1:]):
        for w, v in beats[a].items():
            if isinstance(v, dict) and v.get("state") == "no-cards":
                out[w] = out.get(w, 0) + min(b - a, cap)
    return out
