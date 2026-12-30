"""Quote the user's exact words in a routed request (#4217, part of #1728).

Pure functions, no I/O. The receptionist answers "ROUTE: new: "WORDS"";
WORDS must be a substring of something the user typed, else it is a
paraphrase and is refused (RCA 0075).

Answer format: one line per separate ask, each starting "ROUTE: new"
and carrying the quote in double quotes (no quotes: the rest of the
line is the quote).
"""
import re

ROUTE_RE = re.compile(r"^[ \t]*ROUTE:[ \t]*new\b[ \t:|-]*(.*)$", re.I | re.M)


def norm(s):
    return " ".join((s or "").split())


def check_quote(quote, user_turns):
    """True only when quote is a non-empty substring of a user turn."""
    q = norm(quote)
    return bool(q) and any(q in norm(t) for t in user_turns or [])


def split_asks(answer):
    """Quotes from every 'ROUTE: new' line, in order."""
    out = []
    for rest in ROUTE_RE.findall(answer or ""):
        m = re.search(r'"([^"]+)"', rest)
        out.append(norm(m.group(1) if m else rest))
    return [q for q in out if q]


def choose_requests(answer, retry_answer, newest_user_msg, user_turns=None):
    """One request per ask: the answer's quotes if all pass, else the
    retry's, else the newest user message verbatim."""
    turns = list(user_turns or []) + [newest_user_msg]
    for ans in (answer, retry_answer):
        qs = split_asks(ans)
        if qs and all(check_quote(q, turns) for q in qs):
            return qs
    return [newest_user_msg]


def choose_request(answer, retry_answer, newest_user_msg, user_turns=None):
    """The first request of choose_requests."""
    return choose_requests(answer, retry_answer, newest_user_msg, user_turns)[0]
