"""relay_line.py (#4216, part of #1728): one short plain line per
case update for the comms-app chat relay.

The user (#4216): "Like just say case #xxxx 'about the thing' has
been closed". relay_line() turns a case update into a line such as
"Case #3411 (dev and staging plan) is closed." An answer to the
user's own question (kind "answer") comes back whole.
Pure: no I/O. Wiring into serve-comms-app.py is a follow-up card.
"""
import re

TOPIC_MAX = 40                      # chars of the topic

WHAT = {
    "closed": "is closed",
    "verify": "moved to Verify",
    "test": "needs your test",
    "reply": "has a new reply",
}

_TAGS = [
    re.compile(r"\[L\d[^\]]*\]"),                 # [L4 router] ...
    re.compile(r"\bdl-[0-9a-f]{8}\b:?"),          # dl- keys
    re.compile(r"\(part of #\d+\)", re.I),       # (part of #N)
]


def topic(title, limit=TOPIC_MAX):
    """Card title without tags, cut at a word to at most limit."""
    t = title or ""
    for rx in _TAGS:
        t = rx.sub(" ", t)
    t = " ".join(t.split()).strip(" :-,;")
    if len(t) <= limit:
        return t
    cut = t[:limit + 1].rsplit(" ", 1)[0] if " " in t[:limit + 1] \
        else t[:limit]
    return cut.rstrip(" :-,;") + "..."


def relay_line(number, title, body, kind, url=""):
    """One line for a case update; body whole for kind 'answer'."""
    if kind == "answer":
        return body
    what = WHAT.get(kind, "has an update")
    t = topic(title)
    line = f"Case #{number}" + (f" ({t})" if t else "") + f" {what}."
    return line + (f" {url}" if url else "")
