"""Card-time check for Reddit broker cards (#5281, decision 0363).

A worker cannot run the live quarantined Reddit reader
(modules/agent-firewall/summarize-reddit-quarantined): its venv is not
on the worker host, and the router's broker runs main's code, never a
branch (RCA 0263). So a card whose Done-when asks for a live broker
run can never be met by its worker. note(text) returns the note the
filer appends to such a card: the worker proves it with a hermetic
test and a "## Live check:" line that deploy-main runs after the merge.
"""
import re

# a live/real/one run (or "run it live") near the reader or the broker
_READER = r"(?:summarize-reddit-quarantined|reddit[ -]?(?:broker|reader)|broker)"
_LIVE = r"(?:live|real|one|a|manual)\s+(?:reddit\s+)?(?:run|call|query|search)"
LIVE_RX = re.compile(
    r"%s[^.\n]{0,80}?%s|%s[^.\n]{0,80}?\b(?:run|runs|ran)\b[^.\n]{0,20}?\blive\b"
    r"|\blive\b[^.\n]{0,20}?%s" % (_LIVE, _READER, _READER, _READER), re.I)

NOTE = (
    "Broker note (#5281, decision 0363): no worker can run the live "
    "Reddit reader or the broker on its branch (RCA 0263). Read any "
    "\"live run\" in this card as: a hermetic test that pins the "
    "changed line (fake reader, no network), plus a \"## Live check:\" "
    "line in the PR body that deploy-main runs after the merge. Do "
    "not flag the card for the live run.")


def asks_live_run(text):
    return bool(LIVE_RX.search(text or ""))


def note(text):
    """The note to append, or "" when the card asks for no live run."""
    if not asks_live_run(text) or NOTE in (text or ""):
        return ""
    return NOTE
