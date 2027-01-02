"""#5008 (part of #4834, #1728): the decision brief a manager hands to a
spec agent, and the gate that checks the agent's spec against it.

Brief (wiki/howto/spec-brief.md), at most MAX_BYTES, ASCII:
  Quote: "the user's words" (chat AT)
  Decision: 3-5 lines
  Evidence: one kept path per line ("- PATH")
  Tried: what was tried and failed
  Done when: one item per line ("- ITEM")
The brief, not the manager's memory, carries the facts: the gate refuses
a spec that leaves out the quote, an evidence path or a done-when item.
"""
import re

MAX_BYTES = 1536
SECTIONS = ("Quote", "Decision", "Evidence", "Tried", "Done when")
HEAD = re.compile(r"^(%s):[ \t]*(.*)$" % "|".join(SECTIONS))


def parse(text):
    """({section: [line, ...]}, problems)."""
    secs, cur = {}, None
    for line in text.splitlines():
        m = HEAD.match(line)
        if m:
            cur = m.group(1)
            secs[cur] = [m.group(2).strip()] if m.group(2).strip() else []
        elif cur and line.strip():
            secs[cur].append(line.strip())
    bad = []
    if len(text.encode("utf-8")) > MAX_BYTES:
        bad.append("brief is %d bytes, over the %d byte cap"
                   % (len(text.encode("utf-8")), MAX_BYTES))
    if not text.isascii():
        bad.append("brief is not ASCII")
    bad += ["brief has no %s: part" % s for s in SECTIONS if not secs.get(s)]
    return secs, bad


def _item(line):
    return re.sub(r"^[-*]\s+", "", line).strip()


def items(secs):
    """The facts a spec must repeat: (kind, text) in brief order."""
    out = []
    q = " ".join(secs.get("Quote", []))
    m = re.search(r'"(.+)"', q)
    out.append(("quote", (m.group(1) if m else q).strip()))
    for kind, sec in (("evidence", "Evidence"), ("done-when", "Done when")):
        out += [(kind, _item(x)) for x in secs.get(sec, []) if _item(x)]
    return out


def _norm(s):
    return " ".join(s.split())


def misses(brief, spec):
    """Names of the brief items missing (verbatim, whitespace folded) from SPEC."""
    secs, bad = parse(brief)
    if bad:
        return bad
    have = _norm(spec)
    return ["%s: %s" % (k, t[:80]) for k, t in items(secs) if _norm(t) not in have]
