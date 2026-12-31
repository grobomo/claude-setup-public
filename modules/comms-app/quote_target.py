"""#4524 (RCA 0143, part of #1728): a quoted message belongs to its
author. When the user quotes an update or a worker and asks for a
change, the receptionist must not take the change on itself. Pure:
no I/O; serve-comms-app.py runs one retry turn on a hit."""
import re

# First line of the user's message: "> [AUTHOR, ...] text" (quote_tag
# in chat_threads.py writes it).
TAG = re.compile(r"\A\s*>\s*\[([^,\]]+)")
OWN = {"receptionist", "user", "you"}
# The answer takes the change on itself.
SELF = re.compile(
    r"\b(i(?:'ll| will) (stop|leave out|drop|skip|no longer|not)"
    r"|i won'?t\b|my (standing )?instructions|my (own )?(replies|answers))"
    r"|^\s*Title:\s*Receptionist\b", re.I | re.M)
QUOTE_ASK = ("The user quoted a message written by {who}, not by you. A "
             "request to change it goes to its author: an update -> the "
             "update writer (modules/comms-app/relay_line.py), a worker -> "
             "that worker. Do not promise to change your own replies. "
             "Write the reply again: say you are passing it on, then "
             "Title:, Details: (name the author and quote the text), "
             "Priority: and a ROUTE: line.")


def author(text):
    """Quote author of the user's message, lowercased, or ''."""
    m = TAG.match(text or "")
    return m.group(1).strip().lower() if m else ""


def misdirected(text, answer):
    """The author of the quoted message, when the answer takes a change
    to that message on itself; else ''."""
    who = author(text)
    if not who or who in OWN:
        return ""
    return who if SELF.search(answer or "") else ""
