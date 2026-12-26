"""Seeded event logs for the phase5 tests (#1804). Fixed numbers, no randomness."""
import json
H, D = 3600, 86400


def ev(t, typ, **d):
    return {"id": 0, "type": typ, "at": t, "agent": "t", "data": d}


def day_events(t0, bad=None):
    """One day from t0: 20 replies (latency 60..1200 s, p95 = 1140), 20 merges
    (latency 100..2000 s, p95 = 1900), ready 2 h with 3 slots busy 2 h each
    (busy 100%), one user item waiting 600 s. `bad` adds one fault
    ("quiet" removes the samples instead)."""
    e = []
    for i in range(20):
        e += [ev(t0 + i * 1000, "msg_in", key=i), ev(t0 + i * 1000 + 60 * (i + 1), "reply_sent", key=i)]
        e += [ev(t0 + i * 1000, "verdict_ok", pr=i), ev(t0 + i * 1000 + 100 * (i + 1), "merged", pr=i)]
    e += [ev(t0 + 5000, "task_ready", task="a"), ev(t0 + 5000 + 2 * H, "task_started", task="a")]
    for s in "xyz":
        e += [ev(t0 + 5000, "lease_start", slot=s), ev(t0 + 5000 + 2 * H, "lease_end", slot=s)]
    e += [ev(t0 + 7000, "user_wait", item="u"), ev(t0 + 7600, "user_done", item="u")]
    if bad == "pain":
        e += [ev(t0 + 100, "pain_open", case="c", owner="secretary"), ev(t0 + 100 + 2 * H, "pain_close", case="c")]
    if bad == "break_glass":
        e.append(ev(t0 + 9000, "break_glass", pair="replies"))
    if bad == "flip":
        e.append(ev(t0 + 9000, "switch_flip", pair="replies", word="old"))
    if bad == "watchdog":
        e.append(ev(t0 + 9000, "watchdog_restart", part="hub", pairs=["replies", "review", "builds"]))
    if bad == "slow":
        for k in "st":  # two slow ones: with 22 samples the p95 is rank 21, a slow one
            e += [ev(t0 + 60000, "msg_in", key=k), ev(t0 + 60000 + 2 * H, "reply_sent", key=k)]
    if bad == "quiet":  # no replies, merges or ready tasks: zero samples for every pair metric
        drop = {"msg_in", "reply_sent", "verdict_ok", "merged", "task_ready", "task_started"}
        e = [x for x in e if x["type"] not in drop]
    return e


def three_days(bad_day=None, bad=None):
    t0 = 1700000000
    e = [ev(t0, "switch_flip", pair="replies", word="new")]
    for d in range(3):
        e += day_events(t0 + d * D, bad if d == bad_day else None)
    e.append(ev(t0 + 3 * D, "tick"))
    return e, t0 + 3 * D


def write(path, events):
    with open(path, "w") as f:
        for x in events:
            f.write(json.dumps(x) + "\n")
