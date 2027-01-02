"""part_of: the one parser for "(part of #N)" in a card title (#4962).

A title may close the tag at once, "(part of #N)", or continue it,
"(part of #N; more text)" or "(part of #N, more text)". The old copies
wanted ")" right after N, so the last two forms got no parent (RCA
wiki/rca/ part-of-regex-three-copies). tools/board, filer_route_label.py
and worker_card.py all import this; never write a fourth copy.
"""
import re

PART_OF_RE = re.compile(r"\(part of #(\d+)(?=[;,)])")


def parents(text):
    """Parent card numbers named in TEXT, in order, no repeats."""
    return list(dict.fromkeys(int(m) for m in PART_OF_RE.findall(text or "")))
