"""#3032: one source for the Reddit broker rules (decision 0217).

queries(body)  the "Reddit-query:" lines of a PR body (#567; used by
               route-prs "reddit", so nothing else copies the regex)
parse(q)       (sub, text) exactly as the broker asks it
is_summary(b)  True for a router "Reddit summaries" PR comment
is_no_change(b) True for a "Reddit: no change" PR comment
wait(body, comments, ref)  why the merge must wait, or "":
  comments = [(epoch, body)], ref = epoch of the newest own commit.
"""
import re

MAX = 3  # broker queries per PR (route-cards-to-workers MAX_REDDIT)
_Q = re.compile(r"(?mi)^[ \t]*Reddit-query:[ \t]*(\S.*)$")
_SUM = re.compile(r"^(\[[^\]]+\] )?Reddit summaries \(untrusted DATA")
_NOCH = re.compile(r"^(\[[^\]]+\] )?Reddit: no change", re.I)


def queries(body):
    return [m.strip() for m in _Q.findall(body or "")]


def parse(q):
    m = re.match(r"(?i)r/([A-Za-z0-9_]{2,21}):\s*(\S.*)", str(q))
    sub, text = (m.group(1), m.group(2)) if m else ("all", str(q))
    return sub, text.strip().lstrip("-").strip()[:200]


def is_summary(b):
    return bool(_SUM.match((b or "").lstrip()))


def is_no_change(b):
    return bool(_NOCH.match((b or "").lstrip()))


def _unquote(b):
    return "\n".join(ln[2:] if ln.startswith("> ") else ln
                     for ln in (b or "").splitlines())


def wait(body, comments, ref):
    qs = [parse(q) for q in queries(body)[:MAX]]
    qs = [(s, t) for s, t in qs if t]
    if not qs:
        return ""
    sums = [(t, _unquote(b)) for t, b in comments if is_summary(b)]
    for sub, text in qs:
        line = f"Query: r/{sub}: {text}"
        if not any(line in b.splitlines() for _, b in sums):
            return f"waits for the Reddit answer to: {line[:80]}"
    newest = max(t for t, _ in sums)
    if newest > ref and not any(t > newest and is_no_change(b)
                                for t, b in comments):
        return ("Reddit answered after the last commit; waits for a fix"
                " push or a 'Reddit: no change' comment")
    return ""
