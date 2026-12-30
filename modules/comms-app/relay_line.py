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


# #4287: plain-word rewrite of a relayed note (user: "I don't
# understand" the janitor note). Method: a short model rewrite
# (Haiku), because a word list cannot explain a new jargon word;
# the raw note is the fallback, so a model failure never hides news.
PLAIN_PROMPT = (
    "Rewrite this update for a manager reading on a phone, in "
    "plain English, at most 3 short sentences. Say first what "
    "happens next for the user. Refer to a card as #N; never "
    "write a dl- key (say a card is being filed instead). Explain "
    "each jargon word once in a few words (restic = backup tool, "
    "jsonl = log file, RCA = write-up of why it broke, gsu = "
    "time-limited admin rights, P0 = most urgent, delegate = a "
    "helper Claude, planner = the Claude that plans cards, worker "
    "= a Claude that builds). Keep facts, add none. ASCII only, "
    "no emojis. Reply with the text only."
)
PLAIN_MAX = 600


def plain_note(note, rewrite):
    """note rewritten in plain words by rewrite(PLAIN_PROMPT, note);
    the raw note when it fails, is empty, is not ASCII or still has
    a dl- key (the rewrite broke the rule)."""
    try:
        out = rewrite(PLAIN_PROMPT, note)
    except Exception:
        return note
    if not isinstance(out, str):
        return note
    out = " ".join(out.split())[:PLAIN_MAX]
    if not out or re.search(r"\bdl-[0-9a-f]{8}\b", out) \
            or not out.isascii():
        return note
    return out
