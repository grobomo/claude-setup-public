"""Master log rules layer (#2893, Phase B of wiki/plans/master-log.md). Stdlib only.

A pure library: it reads master-log events (dicts in the plan's line format:
ts, part, kind, level, subject, fp, msg, ev, origin) and decides a level 0-4
and an action. It does not touch the log file (the writer is tools/master-log,
#2892) and never opens cards: levels 2-4 go to tools/pain-raise and the pain
responder owns the cases and cards.

Rules: master-log-rules/PART.json, {"part": P, "rules": [R, ...]}; R has
"kind" (fnmatch pattern, first match wins), "level" 0-4, optional
"threshold" {"count", "window_s", "level"} (that many events of one
fingerprint inside the window raise the level) and "expected" (bool, a
heartbeat kind; data for the later baseline).
Only a rule may give level 3 or 4. No rule: the level is at most 1. An event
with origin=masterlog is capped at 1 and never raises pain (feedback guard).
Repeats of one fingerprint within 10 min collapse: one action, then a repeat
count (flush() returns the repeat lines). A repeat that reaches a higher
level by threshold is acted on again once at that level.
"""
import calendar, fnmatch, json, os, re, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
RULES_DIR = os.path.join(HERE, "master-log-rules")
PAIN_RAISE = os.path.join(HERE, "..", "..", "tools", "pain-raise")
COLLAPSE_S = 600
ACTIONS = {0: "drop", 1: "note", 2: "pain-low", 3: "pain-high", 4: "pain-critical"}
SEVERITY = {2: 1, 3: 2, 4: 3}  # level -> pain-raise --severity
PART_RE = re.compile(r"^[a-z0-9_-]+$")
sys.path.insert(0, HERE)
import fingerprint as _fp  # noqa: E402


def _check(rule, part):
    def bad(why):
        raise ValueError("%s rules: %s: %r" % (part, why, rule))
    if not isinstance(rule, dict) or not isinstance(rule.get("kind"), str):
        bad("rule needs a kind string")
    if rule.get("level") not in (0, 1, 2, 3, 4):
        bad("level must be 0-4")
    if "expected" in rule and not isinstance(rule["expected"], bool):
        bad("expected must be true or false")
    t = rule.get("threshold")
    if t is not None:
        ok = (isinstance(t, dict) and isinstance(t.get("count"), int) and t["count"] >= 2
              and isinstance(t.get("window_s"), int) and t["window_s"] > 0
              and t.get("level") in (1, 2, 3, 4) and t["level"] > rule["level"])
        if not ok:
            bad("threshold needs count>=2, window_s>0 and a level above the rule's")


def load_rules(part, rules_dir=RULES_DIR):
    """Rules list for PART; [] when the part has no file. ValueError on a bad file."""
    if not PART_RE.match(part or ""):
        return []
    path = os.path.join(rules_dir, part + ".json")
    if not os.path.exists(path):
        return []
    with open(path) as f:
        data = json.load(f)
    rules = data.get("rules")
    if data.get("part") != part or not isinstance(rules, list):
        raise ValueError("%s rules: bad file header" % part)
    for r in rules:
        _check(r, part)
    return rules


def rule_for(rules, kind):
    """First rule whose kind pattern matches KIND, or None (first match wins)."""
    for r in rules:
        if fnmatch.fnmatchcase(kind or "", r["kind"]):
            return r
    return None


def parse_ts(ts):
    return calendar.timegm(time.strptime(ts, "%Y-%m-%dT%H:%M:%SZ"))


def event_fp(ev):
    return ev.get("fp") or _fp.fingerprint(ev.get("part"), ev.get("kind", ""), ev.get("subject"))


def pain_raise(ev, level, count=1):
    """Default raiser: run tools/pain-raise. Returns its exit code."""
    cmd = [sys.executable, PAIN_RAISE, "--kind", str(ev.get("kind")), "--source", str(ev.get("part")),
           "--severity", str(SEVERITY[level]), "--fingerprint", event_fp(ev),
           "--text", "master log level %d: %s" % (level, str(ev.get("msg", ""))[:200])]
    if ev.get("subject"):
        cmd += ["--subject", str(ev["subject"])]
    if ev.get("ev"):
        cmd += ["--evidence", str(ev["ev"])]
    return subprocess.call(cmd)


class Filter:
    """Stateful filter. raiser(ev, level) is called for levels 2-4 (never for origin=masterlog)."""

    def __init__(self, rules_dir=RULES_DIR, raiser=pain_raise):
        self.rules_dir, self.raiser = rules_dir, raiser
        self._rules = {}
        self._hist = {}    # fp -> event times inside the longest threshold window
        self._win = {}     # fp -> {start, count, raised, part, kind}

    def _rules_for(self, part):
        if part not in self._rules:
            self._rules[part] = load_rules(part, self.rules_dir)
        return self._rules[part]

    def _level(self, ev, fp, now):
        base = 1 if ev.get("level", 0) >= 1 else 0  # a claimed level never gives more than a note
        r = rule_for(self._rules_for(ev.get("part")), ev.get("kind", ""))
        if r is not None:
            level = r["level"]
            t = r.get("threshold")
            if t:
                h = [x for x in self._hist.get(fp, []) if now - x < t["window_s"]] + [now]
                self._hist[fp] = h
                if len(h) >= t["count"]:
                    level = t["level"]
        else:
            level = base
        if ev.get("origin") == "masterlog":
            level = min(level, 1)
        return level

    def flush(self, now=None):
        """Repeat lines for windows that ended (all of them when now is None)."""
        out = []
        for fp, w in list(self._win.items()):
            if now is None or now - w["start"] >= COLLAPSE_S:
                if w["count"] > 1:
                    out.append({"kind": "repeat", "part": w["part"], "fp": fp,
                                "count": w["count"], "level": 1})
                del self._win[fp]
        return out

    def process(self, ev, now=None):
        """-> {"level", "action", "repeat_lines"}; action is drop/note/pain-low/pain-high/pain-critical/repeat."""
        now = parse_ts(ev["ts"]) if now is None and ev.get("ts") else (now if now is not None else time.time())
        repeat_lines = self.flush(now)
        fp = event_fp(ev)
        level = self._level(ev, fp, now)
        w = self._win.get(fp)
        if level == 0:
            return {"level": 0, "action": "drop", "repeat_lines": repeat_lines}
        if w is not None:
            w["count"] += 1
            if level <= w["raised"]:
                return {"level": level, "action": "repeat", "repeat_lines": repeat_lines}
            w["raised"] = level
        else:
            self._win[fp] = {"start": now, "count": 1, "raised": level,
                             "part": ev.get("part"), "kind": ev.get("kind")}
        if level >= 2 and ev.get("origin") != "masterlog":
            self.raiser(ev, level)
        return {"level": level, "action": ACTIONS[level], "repeat_lines": repeat_lines}
