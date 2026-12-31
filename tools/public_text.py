"""public_text: keep the home dir out of text posted in public (#4483).

The wiki writing rules allow no home paths in public text, but kept
output paths (claim_gate.kept_dir) are absolute. A poster runs the
evidence gate on the real text first, then posts tilde(text):
HOME/x -> ~/x. holds_home(text) is the check that refuses a body
that still has it (wiki/rca/0110-home-path-in-pr-review.md)."""
import os
import re


def homes(h=None):
    """HOME (or h) and its real path, longest first, no "/" or ""."""
    h = h or os.environ.get("HOME") or os.path.expanduser("~")
    out = {h.rstrip("/"), os.path.realpath(h).rstrip("/")}
    return sorted((x for x in out if len(x) > 1), key=len, reverse=True)


def _rx(home=None):
    alts = "|".join(re.escape(h) for h in homes(home))
    # a whole path part: /home/u or /home/u/x, never /home/user2
    return re.compile(rf"(?:{alts})(?![\w.-])") if alts else None


def tilde(text, home=None):
    """text with every home dir written as ~ (only the posted copy)."""
    rx = _rx(home)
    return rx.sub("~", text or "") if rx else (text or "")


def holds_home(text, home=None):
    """True when text still names the home dir."""
    rx = _rx(home)
    return bool(rx and rx.search(text or ""))
