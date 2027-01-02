"""blocker_prio (#4927, part of #1728): a Queued card whose text names open
P0 PRs that wait over 4 h ranks as prio 1 by itself. Card #4789 sat 25th at
prio 3 while its Done-when named four stuck PRs and a P0 PR waited 19 h.

Pure functions; the router (tools/route-cards-to-workers) reads the card
text and the open PR list and calls them. Not the pain scorer (#3646): that
scores signals into pain records and never sets a card's prio."""
import re

WAIT_S = 4 * 3600
BOOST_PRIO = 1  # above every prio-2 card, below a hand-set prio 0
# "PR 4073", "PRs 4022, 4105, 4071 and 4123", "PR #4073": the number list
# after the word PR/PRs. A bare #N is a card, never a PR here.
_LIST = re.compile(r"\bPRs?\s+#?(\d+(?:\s*(?:,|and|&|/)\s*#?\d+)*)", re.I)
_NUM = re.compile(r"\d+")


def named_prs(text):
    """Sorted PR numbers a card text names ("PR 1", "PRs 2, 3 and 4")."""
    out = set()
    for m in _LIST.finditer(str(text or "")):
        out.update(int(n) for n in _NUM.findall(m.group(1)))
    return sorted(out)


def is_p0_card(card):
    """Card is prio 0 or carries a p0-of-N label."""
    return card.get("prio", 3) == 0 or any(
        str(lb).startswith("p0-of-") for lb in card.get("labels", []))


def stuck_p0_prs(prs, cards, now, wait_s=WAIT_S):
    """Open PRs of a P0 card that wait over wait_s. prs: {pr: (card number
    or None, created epoch or None)}. Returns a set of PR numbers."""
    by = {c["number"]: c for c in cards}
    return {pr for pr, (card, created) in prs.items()
            if created is not None and now - created > wait_s
            and card in by and is_p0_card(by[card])}


def boosted(pool, texts, stuck):
    """{card number: [PR numbers]} for pool cards (prio above BOOST_PRIO)
    whose text names a stuck P0 PR. texts: a function n -> text or None.
    Nothing stuck: no text is read."""
    out = {}
    if not stuck:
        return out
    for x in pool:
        if x.get("prio", 3) <= BOOST_PRIO:
            continue
        hit = [p for p in named_prs(texts(x["number"])) if p in stuck]
        if hit:
            out[x["number"]] = hit
    return out
