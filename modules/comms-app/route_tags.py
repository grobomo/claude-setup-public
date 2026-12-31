"""#4240: ROUTE lines of one receptionist reply (several allowed) and
the check for a promised send that has no ROUTE line."""
import re

ROUTE = re.compile(r"^\s*ROUTE:\s*(.*?)\s*$", re.M)
# A reply that says a send happens later ("next reply", "I will send it
# after ...") instead of sending now.
PROMISE = re.compile(
    r"\b(next (reply|message|answer|turn)|in my next|i(?:'ll| will) "
    r"(send|file|pass|route|queue)\b[^.\n]{0,60}\b(later|next|after|then))",
    re.I)
PROMISE_ASK = ("Your last answer promised to send a request later but has "
               "no ROUTE line for it. Send it now: write its Title:, "
               "Details:, Priority: and a ROUTE: line (one block per "
               "request), do not repeat the rest of the answer.")
# dl-0ef12a86 (#4550): a reply that ends in an offer instead of a send
OFFER = re.compile(
    r"(if you (want|like|'d like)\b[^\n]{0,80}\bI can\b"
    r"|I can send\b|\bwant me to\b|tell me (what|which) you want)"
    r"[^\n]*\Z", re.I)
OFFER_ASK = ("Your last answer ended with an offer instead of sending. "
             "Do not ask or offer: send it now. Write its Title:, "
             "Details:, Priority: and a ROUTE: line, then say it was "
             "sent. Do not repeat the rest of the answer.")


def offer_unsent(answer, n_routes):
    """True when the last line offers to send and nothing is routed."""
    last = ROUTE.sub("", answer).strip().rsplit("\n", 1)[-1]
    return n_routes == 0 and bool(OFFER.search(last))


def parse_tag(tag):
    """One ROUTE text -> (target, why); '#N why', 'new why', else '?'."""
    m = re.match(r"#(\d+)\s*(.*)", tag)
    if m:
        return "#" + m.group(1), m.group(2)
    if tag.lower().startswith("new"):
        return "new", tag[3:].strip()
    return "?", tag


def parse_routes(text):
    """Every ROUTE line of the reply, in order: [(target, why)]."""
    return [parse_tag(t) for t in ROUTE.findall(text)]


def promise_unsent(answer, n_routes):
    """True when the answer promises a later send and nothing is routed."""
    return n_routes == 0 and bool(PROMISE.search(ROUTE.sub("", answer)))


def queue_routes(send, log, sid, routes):
    """#4243: call send(log, sid, target, why) once per route, in order.
    Returns the last target if every call queued, else ""."""
    sent = [send(log, sid, t, w) for t, w in routes]
    return sent[-1] if sent and all(sent) else ""
