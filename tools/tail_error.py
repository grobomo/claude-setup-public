"""tail_error: the useful part of a failed command's output (#2068).

A Python traceback ends with the error line, so cutting it to its
first N characters (`stderr.strip()[:200]`) logs only the "File ..."
frames and loses the cause. error_tail() keeps the LAST non-empty
lines, cut from the front. Use it where the callee is one of our own
Python tools (secretary, board, ...). For gh (one short line) the old
head cut is fine.

  error_tail(r.stderr, r.stdout)  # first non-blank text wins
"""

MAX_LINES = 3
MAX_CHARS = 300


def error_tail(*texts, max_lines=MAX_LINES, max_chars=MAX_CHARS):
    """Last max_lines non-empty lines of the first non-blank text,
    joined by " | ", at most max_chars long (the front is cut)."""
    for text in texts:
        lines = [l.strip() for l in (text or "").splitlines() if l.strip()]
        if lines:
            out = " | ".join(lines[-max_lines:])
            return out if len(out) <= max_chars else out[-max_chars:]
    return ""
