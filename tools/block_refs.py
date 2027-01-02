"""block_refs: the blocker references unblock-cards can read (#1675).

One copy of the pattern: unblock-cards parses `Blocked:` notes with it and
`board block` checks, before posting, that its note has one (#1661 and
#1670 stayed blocked: their reason was a bare number nobody could read).
"""
import json
import os
import re

REF = re.compile(r"\bPR\s*#?(\d+)|#(\d+)")
DL = re.compile(r"\bdl-[0-9a-f]{8}\b")  # #4948: a delegate key
BARE = re.compile(r"#?\d+(?:[\s,]+#?\d+)*")
# #2225: the claim gate (#1607) needs "Evidence:" at a line start
SECTION = re.compile(r"^[ \t]*(?:Evidence|Sources):", re.M)


def split_evidence(text):
    """(reason, section): section starts at the first line that begins
    with Evidence: or Sources: ("" if none). Its refs are proof, not
    blockers (#2225)."""
    m = SECTION.search(text)
    if not m:
        return text, ""
    return text[:m.start()], text[m.start():].strip("\n").rstrip()


def refs(text):
    """([issue numbers], [PR numbers]) named in text; a number named
    as a PR is a PR, not a card."""
    pr = {int(a) for a, _ in REF.findall(text) if a}
    iss = {int(b) for _, b in REF.findall(text) if b}
    return sorted(iss - pr), sorted(pr)


def dl_keys(text):
    """Delegate keys named in text, in order, no repeats (#4948)."""
    return list(dict.fromkeys(DL.findall(text)))


def dl_state(key, state=None):
    """#4948: "open" (in delegate.jsonl, no done row), "done" (a done
    row) or None (never filed or ledger unreadable: fail closed)."""
    state = state or os.environ.get("STATE_DIR") or os.path.expanduser(
        "~/.local/state/claude-setup")
    st = None
    try:
        with open(os.path.join(state, "delegate.jsonl"), encoding="utf-8") as f:
            for line in f:
                try:
                    r = json.loads(line)
                except ValueError:
                    continue
                if isinstance(r, dict) and r.get("key") == key:
                    st = "done" if r.get("done") or st == "done" else "open"
    except OSError:
        return None
    return st


def block_note(why, manual=False):
    """The reason `board block` may post, or None when unreadable.
    Only digits -> "waits on #N". No #N / PR N -> None, unless manual
    (a user wait): then "(manual unblock)" is appended. An Evidence: or
    Sources: section is kept as is after a blank line (#2225); the
    checks see only the reason before it."""
    why, ev = split_evidence(why)
    note = _reason(" ".join(why.split()), manual)
    return note + "\n\n" + ev if note and ev else note


def _reason(why, manual):
    if not why:
        return None
    if BARE.fullmatch(why):
        return "waits on " + ", ".join("#" + n for n in re.findall(r"\d+", why))
    keys = dl_keys(why)
    if keys:  # #4948: every named key must be in the ledger
        return why if all(dl_state(k) for k in keys) else None
    if REF.search(why):
        return why
    return f"{why} (manual unblock)" if manual else None


def self_refs(n, iss, prs, titles):
    """#4705: refs that are the card's own: '#n' itself, or a PR in
    TITLES ({open PR number: title}) whose title starts with #n (as
    card_blocked.card_of reads it). Returns (self issues, self PRs).
    A card cannot wait on its own PR: the sweep skips a blocked card's
    PR, and unblock-cards lifts only when that PR merges."""
    from card_blocked import card_of
    n = int(n)
    return ([i for i in iss if i == n],
            [p for p in prs if p in titles and card_of(titles[p]) == str(n)])
