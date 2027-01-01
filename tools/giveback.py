"""#4775 (RCA 0186): the one list of router give-back comments.

The router tags every comment that hands a card back to the manager
with MARKER (tag()). The clock job free-specced-manager-cards skips a
card whose newest give-back comment is newer than its newest Plan:
line (is_back()). LEGACY matches the untagged comments written before
the marker existed."""
import re

MARKER = "[handed back]"
LEGACY = re.compile(r"ended without a PR \(failure|not started|no answer|flagged \d+x", re.I)


def tag(text):
    """text with the give-back marker at the end (tests match the start)."""
    return f"{text} {MARKER}"


def is_back(text):
    """True if this comment says the router gave the card back."""
    return MARKER in text or bool(LEGACY.search(text))
