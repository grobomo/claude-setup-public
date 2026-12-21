"""Pain fingerprint (#1775). Same trouble, same fingerprint.

sha256 of "source|kind|subject" with hashes and digits stripped from the
subject, so "PR 1057 head a1b2c3d4e5f6" and "PR 1058 head 9f8e7d6c5b4a" merge
(plan: wiki/plans/rebuild-phase-3.md, signal model). An emitter may pass its
own fingerprint; then this is not used.
"""
import hashlib
import re

# a word after one of these is a commit id, even a short one ("head abc")
_AFTER_KEYWORD = re.compile(r"\b(head|sha|commit|rev|hash)([ :=]+)[0-9a-f]{3,}\b", re.I)
# a long hex run holding a digit, or any run of 32+ (a real hash); words like "defaced" stay
_HASH = re.compile(r"\b(?=[0-9a-f]*\d)[0-9a-f]{7,}\b|\b[0-9a-f]{32,}\b", re.I)
_DIGITS = re.compile(r"\d+")


def normalize(subject):
    """Strip hashes first (their digits would leave letter stubs), then digits."""
    s = _AFTER_KEYWORD.sub(r"\1\2", subject or "")
    s = _HASH.sub("", s)
    s = _DIGITS.sub("", s)
    return " ".join(s.split())


def compute(source, kind, subject):
    text = "%s|%s|%s" % (source, kind, normalize(subject))
    return hashlib.sha256(text.encode("utf-8")).hexdigest()
