"""block_refs: the blocker references unblock-cards can read (#1675).

One copy of the pattern: unblock-cards parses `Blocked:` notes with it and
`board block` checks, before posting, that its note has one (#1661 and
#1670 stayed blocked: their reason was a bare number nobody could read).
"""
import re

REF = re.compile(r"\bPR\s*#?(\d+)|#(\d+)")
BARE = re.compile(r"#?\d+(?:[\s,]+#?\d+)*")


def refs(text):
    """([issue numbers], [PR numbers]) named in text; a number named
    as a PR is a PR, not a card."""
    pr = {int(a) for a, _ in REF.findall(text) if a}
    iss = {int(b) for _, b in REF.findall(text) if b}
    return sorted(iss - pr), sorted(pr)


def block_note(why, manual=False):
    """The reason `board block` may post, or None when unreadable.
    Only digits -> "waits on #N". No #N / PR N -> None, unless manual
    (a user wait): then "(manual unblock)" is appended."""
    why = " ".join(why.split())
    if not why:
        return None
    if BARE.fullmatch(why):
        return "waits on " + ", ".join("#" + n for n in re.findall(r"\d+", why))
    if REF.search(why):
        return why
    return f"{why} (manual unblock)" if manual else None
