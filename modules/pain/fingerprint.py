"""Pain fingerprint (#1775, Phase 3 step 2). Stdlib only.

fingerprint = sha256 of "source|kind|subject", with hashes and digits in the
subject replaced by "#", so "PR 1057 head 3f2a9c1" and "PR 1057 head 9be04d7"
(and PR 1058) give one fingerprint: repeats merge into one case (plan:
wiki/plans/rebuild-phase-3.md, "Data"). An emitter may pass its own.
"""
import hashlib, re

# a hash: 7-64 hex chars with at least one digit and one letter (git short sha up to sha256)
HASH = re.compile(r"\b(?=[0-9a-f]*[0-9])(?=[0-9a-f]*[a-f])[0-9a-f]{7,64}\b", re.I)
DIGITS = re.compile(r"\d+")


def normalize(subject):
    """Subject with hashes and digit runs replaced by '#'."""
    s = HASH.sub("#", subject or "")
    return DIGITS.sub("#", s)


def fingerprint(source, kind, subject):
    raw = "%s|%s|%s" % (source or "", kind, normalize(subject))
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()
