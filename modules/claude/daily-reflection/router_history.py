"""Shared reader for router-history.jsonl (#916, from #913).

One heartbeat line per router run:
{"time": EPOCH, "workers": {NAME: {"state": STATE}}}.
Used by score-manager.py; tools/report-card-flow (#913) can import
this instead of keeping its own copy.
"""
import json

MAX_GAP = 15 * 60  # a heartbeat counts for at most 15 min


def worker_states(lines, since, now, max_gap=MAX_GAP):
    """{state: seconds} summed over all workers, time-weighted.
    Each beat lasts until the next one, at most max_gap. The same
    time twice is one beat. Bad lines are skipped."""
    beats = {}
    for line in lines:
        try:
            h = json.loads(line)
            t = int(h["time"])
        except (ValueError, KeyError, TypeError):
            continue
        if since <= t <= now and isinstance(h.get("workers"), dict):
            beats[t] = h["workers"]
    tot = {}
    ks = sorted(beats)
    for i, t in enumerate(ks):
        gap = min((ks[i + 1] if i + 1 < len(ks) else now) - t, max_gap)
        for v in beats[t].values():
            st = v.get("state") if isinstance(v, dict) else str(v)
            tot[st] = tot.get(st, 0) + gap
    return tot
