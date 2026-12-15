"""Is a new issue a question? Pure function, no I/O (#480, plan l1-auto-triage step 3).

A question starts with a question word, or the title or the first
body line ends with "?". Words that also start commands ("do", "will",
"please") are left out on purpose: a wrong "yes" only costs one cheap
L2 answer that Claude checks; a wrong "no" is today's behaviour.
"""
import re

STARTS = ("why", "how", "what", "when", "where", "which", "who", "whose",
          "is", "are", "can", "could", "does", "did", "should", "would")
_WORD = re.compile(r"[a-z']+")


def first_line(body):
    for ln in (body or "").splitlines():
        if ln.strip():
            return ln.strip()
    return ""


def is_question(title, body=""):
    """True if the title or the first non-empty body line asks something."""
    title = (title or "").strip()
    line = first_line(body)
    if title.endswith("?") or line.endswith("?"):
        return True
    m = _WORD.match(title.lower())
    return bool(m) and m.group(0) in STARTS
