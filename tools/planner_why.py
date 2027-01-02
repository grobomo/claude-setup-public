"""planner_why: the one parser for "Why: planner draft KEY" (#4768).

Two forms (#4031): "Why: planner draft KEY" and
"Why: planner draft STEP N (KEY)". #4768: the text may sit mid-line
(a body wrapped as one line, #4257), so it is not anchored at line
start; it only needs no word character or "-" just before "Why:".
Used by tools/board, tools/route-cards-to-workers and
modules/runner/collect-planner-feeds (lesson 2513: one site per
pattern, not three copies).
"""
import re

WHY_RE = re.compile(r"(?<![\w-])Why:[ \t]*planner draft[ \t]+"
                    r"(?:STEP[ \t]+\d+[ \t]*\(([^()\s]+)\)|(\S+))",
                    re.I)


def _key(m):
    # First word after "planner draft", less one trailing . , ; : (#4113)
    return m.group(1) or re.sub(r"[.,;:]$", "", m.group(2))


def why_keys(text):
    """Every key named by a Why text in TEXT, in order, lower case
    (the feed compares keys lower case)."""
    return [_key(m).lower() for m in WHY_RE.finditer(text or "")]


def first_key(text):
    """The first key as written (board and router keep its case),
    or "" when TEXT names none."""
    m = WHY_RE.search(text or "")
    return _key(m) if m else ""
