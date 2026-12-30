"""split_tree.py (#2080): the sub-cards of a card, as a flat list in tree
order, from board lines "#N [Status] TITLE {tags}". A sub-card is a card
whose title says "(part of #P)" (the router split rule, PART_OF_RE in
tools/board). Pure: no network, so a test feeds it fake lines."""
import re

LINE = re.compile(r"#(\d+) \[([^\]]*)\] (.*)")
PART = re.compile(r"\(part of #(\d+)\)")
TAGS = re.compile(r"(\s*\{[\w-]+\})+\s*$")
MAX_DEPTH = 5  # a loop (A part of B, B part of A) cannot run away


def parse(lines):
    """-> {n: (status, title, parent or None)}; title without tags and
    without the "(part of #P)" mark."""
    out = {}
    for l in lines:
        m = LINE.match(l)
        if not m:
            continue
        title = TAGS.sub("", m.group(3))
        p = PART.search(title)
        title = " ".join(PART.sub("", title).split())
        out[int(m.group(1))] = (m.group(2), title, int(p.group(1)) if p else None)
    return out


def tree(lines, n):
    """Sub-cards of card n, depth first, by card number:
    [{"n", "title", "status", "depth"}], depth 1 = child of n. No
    sub-cards: []."""
    cards = parse(lines)
    kids = {}
    for k, (_, _, p) in sorted(cards.items()):
        if p is not None and p != k:
            kids.setdefault(p, []).append(k)
    out, seen = [], {n}

    def walk(p, depth):
        for k in kids.get(p, []):
            if k in seen or depth > MAX_DEPTH:
                continue
            seen.add(k)
            out.append({"n": k, "title": cards[k][1], "status": cards[k][0], "depth": depth})
            walk(k, depth + 1)
    walk(n, 1)
    return out
