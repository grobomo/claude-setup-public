"""#4759 (part of #1728): what a full-spec delegate text is.

One parser for the producer (tools/delegate refuses a text this
rejects) and the consumer (start-planner-run posts such a row with no
draft, dl-aa70087f), so the two cannot drift. A full spec is:
  [p0-support:NAME ] [[L4] ]Plan: TITLE. [Facts: ..] Step 1: ..
  Files: a, b. Done when: ..
The p0-support tag (p0-support.py counts coverage by it) may come first.
"""
import re

SPEC_LABELS = re.compile(r"(?:^|\s)(Facts|Step \d+|Files|Done when|Why|Undo"
                         r"|Proof signal named on the card):\s")
MD_LINK = re.compile(r"\[([^\]]*)\]\([^)]*\)")
HEAD = re.compile(r"(?:p0-support:\S+ )?(?:\[L\d\] )?Plan: ")
TEMPLATE = ("Plan: TITLE. Step 1: WHAT. Files: a.py, b.sh. "
            "Done when: TEST PASSES.")


def parse(fact):
    """(item or None, missing): missing names the absent parts."""
    body = MD_LINK.sub(r"\1", " ".join(str(fact or "").split()))
    m = HEAD.match(body)
    if not m:
        return None, ['a "Plan: TITLE" start']
    marks = list(SPEC_LABELS.finditer(body))
    parts, steps = {}, []
    for i, mk in enumerate(marks):
        end = marks[i + 1].start() if i + 1 < len(marks) else len(body)
        txt = body[mk.end():end].strip()
        if mk.group(1).startswith("Step "):
            steps.append(f"{mk.group(1)}: {txt}")
        else:
            parts.setdefault(mk.group(1), txt)
    files = [f.replace("(new)", "").strip()
             for f in parts.get("Files", "").rstrip(".").split(",")]
    files = [f for f in files if f]
    head = body[m.end():marks[0].start() if marks else len(body)].strip()
    title = re.split(r"(?<=[.?!])\s", head)[0][:160].rstrip(".")
    missing = [n for n, ok in (("a title after Plan:", title),
                               ('a "Step 1:" part', steps),
                               ('a "Files:" part', files),
                               ('a "Done when:" part', parts.get("Done when")))
               if not ok]
    if missing:
        return None, missing
    return {"title": title, "problem": head,
            "found": parts.get("Facts") or head,
            "approach": " ".join(steps), "files": files,
            "accept": parts["Done when"]}, []


def spec_item(key, fact):
    """The planner item of a full-spec delegate text, else None."""
    it, _ = parse(fact)
    return dict(it, step=key) if it else None


def missing_parts(text):
    """[] when TEXT is a full spec, else the names of what is missing."""
    return parse(text)[1]


import re as _re

_N = r"(?:two|three|four|five|six|seven|[2-9])"
SEVERAL_CARDS = _re.compile(
    r"\b" + _N + r"\s+(?:\w+\s+)?cards\b|\bcards\s+for\s+parts?\b", _re.I)


def asks_several_cards(text):
    """#5212: True when TEXT asks for several cards ("three cards"):
    one key must be one card, else the feed drops the whole key when the
    first card is filed (collect-planner-feeds, #4113)."""
    return bool(SEVERAL_CARDS.search(text))
