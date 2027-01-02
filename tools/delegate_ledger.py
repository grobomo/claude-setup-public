"""Shared core of tools/delegate-ledger and tools/file-delegate-cards
(#4834, decision record in wiki/decisions, RCA-free new feature).

One state per delegate key, computed from two append-only logs in
STATE_DIR:
  delegate.jsonl        rows of tools/delegate ({key,t,text} and
                        {key,t,done:true})
  delegate-cards.jsonl  rows of the filer: {key,t,state,card,reason}
                        state = carded | retry | dead | requeue
States: pending [REASON], carded #N, folded [#N] done, folded by KEY
(a later delegate says "supersedes KEY", #4864), dead REASON.
A board title "KEY: ..." (when titles are given) also means carded.
"""
import json
import os
import re

FULL_HEAD = re.compile(r"^\s*(Plan|Job):", re.I)
FULL_BODY = re.compile(r"\bSteps\b|\bDone when\b", re.I)
KEY_RE = re.compile(r"^dl-[0-9a-f]{8}$")
SUPERSEDES = re.compile(r"\bsupersedes (dl-[0-9a-f]{8})\b", re.I)
# #5247: a text that refiles, supersedes or replaces a key names it
REFILES = re.compile(r"\b(?:refil(?:e|es|ed|ing)|supersed(?:e|es|ed|ing)|"
                     r"replac(?:e|es|ed|ing))\s+(?:of\s+)?(dl-[0-9a-f]{8})\b", re.I)


def inherited_user(text, user_keys):
    """#5247: the user key that TEXT refiles, supersedes or replaces, or None."""
    for x in REFILES.findall(text or ""):
        if x in user_keys:
            return x
    return None


SUPPLY_RE = re.compile(r"p0-support:|start-planner-run|p0_step\.py|"
                       r"route-cards-to-workers|route-start|check-claims")


def supply_keys(rows):
    """#4578: keys whose delegate rows carry the tag p0-support: or
    name a part of the planner/router supply chain."""
    return {r["key"] for r in rows
            if r.get("kind", "delegate") == "delegate" and r.get("key") and
            SUPPLY_RE.search(" ".join(str(r.get(f, ""))
                                      for f in ("title", "fact", "text")))}


def user_keys(rows):
    return {r.get("key") for r in rows
            if r.get("kind", "delegate") == "delegate"
            and r.get("priority") == "user"}


def band_of(rows):
    """#4945, #3868, #4578: one band order for every path that hands out
    delegate keys (p0_step pick, file-delegate-cards): 0 user, 1 supply,
    2 rest. Returns a function key -> band."""
    pri, sup = user_keys(rows), supply_keys(rows)
    return lambda k: 0 if k in pri else 1 if k in sup else 2


def state_dir():
    return (os.environ.get("STATE_DIR")
            or os.path.expanduser("~/.local/state/claude-setup"))


def rows(name):
    try:
        f = open(os.path.join(state_dir(), name), encoding="utf-8",
                 errors="replace")
    except OSError:
        return []
    out = []
    with f:
        for line in f:
            try:
                r = json.loads(line)
            except ValueError:
                continue
            if isinstance(r, dict) and KEY_RE.match(str(r.get("key", ""))):
                out.append(r)
    return out


def rows_any(name):
    """Rows of a state log that carry no key (delegate-backlog.jsonl)."""
    try:
        lines = open(os.path.join(state_dir(), name), encoding="utf-8",
                     errors="replace").read().splitlines()
    except OSError:
        return []
    out = []
    for line in lines:
        try:
            r = json.loads(line)
        except ValueError:
            continue
        if isinstance(r, dict):
            out.append(r)
    return out


def full_spec(text):
    """A job the filer may card on its own: Plan:/Job: plus Steps or
    Done when."""
    return bool(FULL_HEAD.match(text or "") and FULL_BODY.search(text))


def title_of(text):
    """First sentence after the Plan:/Job: head, at most 100 chars."""
    t = " ".join(FULL_HEAD.sub("", text or "", count=1).split())
    m = re.match(r"(.+?[.!?])(\s|$)", t)
    t = m.group(1) if m else t
    return t if len(t) <= 100 else t[:97].rstrip() + "..."


def ledger(titles=None):
    """{key: dict(state, card, reason, t, text, tries, last)} in first-seen
    order. titles: {card_number: title} or None (board not read)."""
    led = {}
    for r in rows("delegate.jsonl"):
        k = r["key"]
        e = led.setdefault(k, {"t": r.get("t", 0), "text": "", "done": False,
                               "card": None, "dead": None, "tries": 0,
                               "last": 0, "folded_by": None, "user": False,
                               "held": False})
        if r.get("priority") == "user":
            e["user"] = True
        if r.get("held"):
            e["held"] = True
        if r.get("done"):
            e["done"] = True
        elif r.get("text"):
            e["text"] = r["text"]
    for r in rows("delegate-cards.jsonl"):
        e = led.get(r["key"])
        if e is None:
            continue
        s = r.get("state")
        if s == "carded":
            e["card"] = r.get("card")
        elif s == "retry":
            # #4980: a try that failed on an API limit is a skip
            if not re.search(r"rate limit|RATE_LIMITED", r.get("reason") or "", re.I):
                e["tries"] += 1
                e["last"] = r.get("t", 0)
        elif s == "dead":
            e["dead"] = r.get("reason") or "no reason"
        elif s == "requeue":
            e["dead"], e["tries"], e["last"] = None, 0, 0
    for n, title in (titles or {}).items():
        m = re.match(r"(dl-[0-9a-f]{8}):", title or "")
        if m and m.group(1) in led and not led[m.group(1)]["card"]:
            led[m.group(1)]["card"] = n
    # a later row that says "supersedes dl-X" folds X (#4864)
    for k, e in led.items():
        for x in SUPERSEDES.findall(e["text"]):
            o = led.get(x)
            if o and x != k and e["t"] > o["t"] and not o["folded_by"]:
                o["folded_by"] = k
    # #5247: a refile of a user key is a user key (oldest first, so a chain holds)
    for k, e in sorted(led.items(), key=lambda x: x[1]["t"]):
        if not e["user"] and inherited_user(
                e["text"], {x for x, o in led.items() if o["user"] and x != k}):
            e["user"] = True
    for e in led.values():
        e["band"] = 0 if e["user"] else 1 if supply_keys(
            [{"key": "k", "text": e["text"]}]) else 2
        c = " #%s" % e["card"] if e["card"] else ""
        if e["done"]:
            e["state"] = "folded%s done" % c
        elif e["card"]:
            e["state"] = "carded" + c
        elif e["folded_by"]:
            e["state"] = "folded by " + e["folded_by"]
        elif e["dead"]:
            e["state"] = "dead " + e["dead"]
        elif e["held"]:
            e["state"] = "pending planner: held, pipe was full"
        elif not full_spec(e["text"]):
            e["state"] = "pending planner: not a full spec"
        elif e["tries"]:
            e["state"] = "pending retry %d" % e["tries"]
        else:
            e["state"] = "pending"
    return led


# #4980: funnel. Stages: filed -> carded -> started -> merged.
# Deadlines (minutes from the key's first row) for user/P0 keys; other
# keys only have to be carded within OTHER_CARDED_MIN.
DEADLINES = (("filed", 15), ("carded", 30), ("started", 240))
OTHER_CARDED_MIN = 24 * 60
MISS_MAX_AGE_MIN = 3 * 24 * 60  # older misses are history, not alarms
STAGES = ("filed", "carded", "started", "merged")
IDLE_COLUMNS = ("", "queued", "backlog", "pending approval")


def load_cards(path):
    """{card number str: item} from the board's saved copy, {} if none."""
    try:
        items = json.load(open(path, encoding="utf-8")).get("items") or []
    except (OSError, ValueError, AttributeError):
        return {}
    return {str(c["number"]): c for c in items
            if isinstance(c, dict) and c.get("number") is not None}


def stage(e, cards):
    """One of STAGES for a ledger entry; cards as from load_cards()."""
    if e["done"]:
        return "merged"
    if not e["card"]:
        return "filed"
    c = cards.get(str(e["card"]))
    if c is None:
        return "carded"
    if str(c.get("state", "")).upper() == "CLOSED" or \
            str(c.get("status", "")).lower() in ("done", "verify"):
        return "merged"
    if str(c.get("status") or "").lower() not in IDLE_COLUMNS:
        return "started"
    return "carded"


def user_cards_without_p1(led, cards):
    """#5247: [card number] of open cards of user keys that lack P1."""
    out = []
    for e in led.values():
        c = cards.get(str(e["card"])) if e["card"] else None
        if (e["user"] and c and not e["done"]
                and str(c.get("state", "")).upper() != "CLOSED"
                and str(c.get("status", "")).lower() not in ("done", "verify")
                and "P1" not in (c.get("labels") or [])):
            out.append(str(e["card"]))
    return out


def funnel(led, cards):
    """{stage: count} over keys that are not folded, dead or planner notes."""
    out = dict.fromkeys(STAGES, 0)
    for e in led.values():
        if e["state"].startswith(("dead", "pending planner")) or e["folded_by"]:
            continue
        out[stage(e, cards)] += 1
    return out


def misses(led, cards, now):
    """[(key, stage, age_min, limit_min)] for keys past the deadline of
    the stage they sit in (user/P0: DEADLINES; others: carded within
    OTHER_CARDED_MIN)."""
    out = []
    for k, e in led.items():
        if e["folded_by"] or e["state"].startswith(("dead", "pending planner")):
            continue
        st = stage(e, cards)
        age = int((now - e["t"]) // 60)
        if st == "merged" or age > MISS_MAX_AGE_MIN:
            continue
        if e["band"] <= 1:
            lim = dict(DEADLINES).get(st)
        else:
            lim = OTHER_CARDED_MIN if st == "filed" else None
        if lim is not None and age > lim:
            out.append((k, st, age, lim))
    return out


def pressure(led, now, max_n=40, max_min=60):
    """(count, oldest_min, reason or None): fresh (under 24 h) pending
    full-spec keys. Reason is set when the pipe is full (#4980)."""
    ages = [int((now - e["t"]) // 60) for e in led.values()
            if e["state"].startswith("pending")
            and not e["state"].startswith("pending planner")
            and now - e["t"] <= 24 * 3600]
    n, old = len(ages), max(ages or [0])
    why = None
    if n > max_n:
        why = "%d full-spec keys pending (limit %d)" % (n, max_n)
    elif old > max_min:
        why = "oldest pending key waits %d min (limit %d)" % (old, max_min)
    return n, old, why


def log(key, state, now, card=None, reason=None):
    d = {"key": key, "t": int(now), "state": state}
    if card is not None:
        d["card"] = card
    if reason:
        d["reason"] = reason
    os.makedirs(state_dir(), exist_ok=True)
    with open(os.path.join(state_dir(), "delegate-cards.jsonl"), "a",  # plain-write: append-only log
              encoding="utf-8") as f:
        f.write(json.dumps(d, sort_keys=True) + "\n")
