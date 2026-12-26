"""Phase 5 measure (#1804): the four targets and the clean-day verdicts.

Input: a list of hub events (dicts: type, at, data), one per fact. Pure
functions, no clock: the caller passes `now`. Times are epoch seconds.

Event types read (data fields):
  msg_in{key}, reply_sent{key}      reply latency = sent.at - in.at
  verdict_ok{pr}, merged{pr}        OK to merged latency
  task_ready{task}, task_started{task}   a task is ready between the two
  lease_start{slot}, lease_end{slot}     a slot is busy between the two
  user_wait{item}, user_done{item}  a user item waits between the two
  pain_open{case,owner}, pain_close{case}
  break_glass{pair}, switch_flip{pair,word}, watchdog_restart{part,pairs}
"""
DAY = 86400
MIN_SAMPLES = 20
TARGETS = {"reply_p95": 30 * 60, "merge_p95": 60 * 60, "busy": 0.80, "user_age": 60 * 60}
ROLES = {
    "replies": ("secretary", "reporter"),
    "review": ("reviewer", "merger"),
    "builds": ("builder", "planner", "dispatcher"),
}
# which metrics decide a pair's clean day (plan: Pair 1 / 2 / 3 metric)
PAIR_METRICS = {
    "replies": ("reply_p95", "user_age"),
    "review": ("merge_p95",),
    "builds": ("busy",),
}


def nearest_rank(values, p):
    """Nearest-rank percentile: sorted value at rank ceil(p/100*n), 1-based."""
    if not values:
        raise ValueError("no values")
    s = sorted(values)
    rank = -(-len(s) * p // 100)  # ceil without floats
    return s[max(1, int(rank)) - 1]


def _pairs_of(events, start_t, end_t, a, b, key):
    """Durations (b.at - a.at) matched on data[key]; counted when b falls in the window."""
    opened, out = {}, []
    for e in sorted(events, key=lambda e: e["at"]):
        k = e.get("data", {}).get(key)
        if e["type"] == a:
            opened.setdefault(k, e["at"])
        elif e["type"] == b and k in opened:
            d = e["at"] - opened.pop(k)
            if start_t <= e["at"] < end_t:
                out.append(d)
    return out


def _intervals(events, start_t, end_t, a, b, key):
    """(start, end) intervals clipped to the window; an unclosed one ends at end_t."""
    opened, out = {}, []
    for e in sorted(events, key=lambda e: e["at"]):
        k = e.get("data", {}).get(key)
        if e["type"] == a:
            opened.setdefault(k, e["at"])
        elif e["type"] == b and k in opened:
            out.append((opened.pop(k), e["at"]))
    out += [(s, end_t) for s in opened.values()]
    return [(max(s, start_t), min(e, end_t)) for s, e in out if e > start_t and s < end_t]


def _merge(iv):
    out = []
    for s, e in sorted(iv):
        if out and s <= out[-1][1]:
            out[-1] = (out[-1][0], max(out[-1][1], e))
        else:
            out.append((s, e))
    return out


def _overlap(a, b):
    """Total seconds of overlap between two merged interval lists."""
    t = 0
    for s1, e1 in a:
        for s2, e2 in b:
            t += max(0, min(e1, e2) - max(s1, s2))
    return t


def p95_result(samples):
    if len(samples) < MIN_SAMPLES:
        return {"n": len(samples), "p95": None, "max": max(samples) if samples else None, "few": True}
    return {"n": len(samples), "p95": nearest_rank(samples, 95), "max": max(samples), "few": False}


def window_metrics(events, start_t, end_t, slots=3):
    """The four numbers for [start_t, end_t)."""
    reply = _pairs_of(events, start_t, end_t, "msg_in", "reply_sent", "key")
    merge = _pairs_of(events, start_t, end_t, "verdict_ok", "merged", "pr")
    ready = _merge(_intervals(events, start_t, end_t, "task_ready", "task_started", "task"))
    ready_s = sum(e - s for s, e in ready)
    busy_s = 0
    for slot in {e["data"].get("slot") for e in events if e["type"] == "lease_start"}:
        iv = _merge(_slot_iv(events, start_t, end_t, slot))
        busy_s += _overlap(iv, ready)
    busy = busy_s / (ready_s * slots) if ready_s else None
    ages = _item_ages(events, start_t, end_t)
    return {
        "reply": p95_result(reply), "merge": p95_result(merge),
        "busy": busy, "ready_s": ready_s,
        "user_age": max(ages) if ages else 0,
    }


def _slot_iv(events, start_t, end_t, slot):
    ev = [e for e in events if e.get("data", {}).get("slot") == slot]
    return _intervals(ev, start_t, end_t, "lease_start", "lease_end", "slot")


def _item_ages(events, start_t, end_t):
    """Age of each user item at its end (or at the window end), for items waiting in the window."""
    opened, ages = {}, []
    for e in sorted(events, key=lambda e: e["at"]):
        k = e.get("data", {}).get("item")
        if e["type"] == "user_wait":
            opened.setdefault(k, e["at"])
        elif e["type"] == "user_done" and k in opened:
            s = opened.pop(k)
            if e["at"] > start_t and s < end_t:
                ages.append(min(e["at"], end_t) - s)
    ages += [end_t - s for s in opened.values() if s < end_t]
    return ages


def _no_data(m, name):
    """No samples for metric `name` in the window (#3308): a quiet day is not proof of a clean one."""
    if name in ("reply_p95", "merge_p95"):
        return m["reply" if name == "reply_p95" else "merge"]["n"] == 0
    if name == "busy":
        return m["busy"] is None
    return False  # user_age: no waiting item is a real 0, not missing data


def _ok(m, name):
    """Is metric `name` inside its target? Too few samples: the max must be inside (p95 <= max)."""
    if name in ("reply_p95", "merge_p95"):
        r = m["reply" if name == "reply_p95" else "merge"]
        v = r["max"] if r["few"] else r["p95"]
        return v is None or v < TARGETS[name]
    if name == "busy":
        return m["busy"] is None or m["busy"] >= TARGETS["busy"]
    return m["user_age"] < TARGETS["user_age"]


def day_verdict(events, pair, start_t, slots=3):
    """(clean?, reasons) for the 24 h window starting at start_t."""
    end_t = start_t + DAY
    why = []
    inw = [e for e in events if start_t <= e["at"] < end_t]
    roles = ROLES[pair]
    opened = {}
    for e in sorted(events, key=lambda e: e["at"]):
        k = e.get("data", {}).get("case")
        if e["type"] == "pain_open" and e["data"].get("owner") in roles:
            opened.setdefault(k, e["at"])
        elif e["type"] == "pain_close" and k in opened:
            s = opened.pop(k)
            if s < end_t and e["at"] > start_t and e["at"] - s > 3600:
                why.append("pain case %s open over 60 min" % k)
    for k, s in opened.items():
        if s < end_t and end_t - s > 3600:
            why.append("pain case %s open over 60 min" % k)
    if any(e["type"] == "break_glass" and e["data"].get("pair") == pair for e in inw):
        why.append("break-glass use")
    if any(e["type"] == "switch_flip" and e["data"].get("pair") == pair for e in inw):
        why.append("switch flip")
    if any(e["type"] == "watchdog_restart" and (pair in e["data"].get("pairs", [])) for e in inw):
        why.append("watchdog restart")
    m = window_metrics(events, start_t, end_t, slots)
    for name in PAIR_METRICS[pair]:
        if _no_data(m, name):
            why.append("no data: " + name)
        elif not _ok(m, name):
            why.append("metric outside target: " + name)
    return (not why), why


def cutover_time(events, pair):
    """The first flip of the pair to `new`; the day clock starts there."""
    ts = [e["at"] for e in events if e["type"] == "switch_flip"
          and e["data"].get("pair") == pair and e["data"].get("word") == "new"]
    return min(ts) if ts else None


def clean_days(events, pair, now, slots=3):
    """Per complete 24 h window since cut-over: list of (start, clean, reasons), the streak, done."""
    t0 = cutover_time(events, pair)
    if t0 is None:
        return [], 0, False
    # the cut-over flip itself is not a "switch flip" reason
    ev = [e for e in events if not (e["type"] == "switch_flip" and e["at"] == t0
                                    and e["data"].get("pair") == pair)]
    days, streak, t = [], 0, t0
    while t + DAY <= now:
        ok, why = day_verdict(ev, pair, t, slots)
        days.append((t, ok, why))
        streak = streak + 1 if ok else 0
        t += DAY
    return days, streak, streak >= 3
