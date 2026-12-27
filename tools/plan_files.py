"""Repo file paths named in a card's Plan text (#877).

The router holds a Queued card whose plan names a file that a card in
Now also names (two workers in one file means merge conflicts). Pure
functions, no I/O. No path found means "no overlap info": never a hold.
"""
import fnmatch
import os
import re

# dir/name.ext or dir/sub/name.ext: at least one slash, a dotted last part.
# Bare names (README.md) are skipped: too many false overlaps.
_RX = re.compile(r"(?<![\w./@:-])((?:[A-Za-z0-9_-][A-Za-z0-9_.-]*/)+[A-Za-z0-9_][A-Za-z0-9_.-]*)")
_TOP = ("tools", "tests", "wiki", "modules", "docs", ".github", "bin", "lib")
# Shared append-only index files: git merges them or the conflict is a
# one-line rebase, so a shared one is never a reason to hold a card.
SHARED_INDEX = ("wiki/README.md", "wiki/lessons/README.md",
                "wiki/inventory/*.md", "tools/local-tests.d/*.conf")
_EXT = re.compile(r"\.[A-Za-z0-9]{1,6}$")
# Repo root, to tell an extensionless modules/ script from a folder
# (#3397). PLAN_FILES_ROOT overrides it (tests run a copy of this file).
_ROOT = os.environ.get("PLAN_FILES_ROOT") or os.path.dirname(
    os.path.dirname(os.path.abspath(__file__)))


def _is_script(p):
    """True when p is an extensionless modules/ path that is a file."""
    return p.startswith("modules/") and os.path.isfile(os.path.join(_ROOT, p))


_FILES_HDR = re.compile(r"^[\s#>*_-]*files?[\s*_]*(?::[\s*_]*(.*))?$", re.I)
_NOTOUCH = re.compile(r"do(?: not|n't)\s+(?:edit|change|touch|modify)|"
                      r"not\s+touch|untouched|must\s+not\s+(?:edit|change)", re.I)
_CLAUSE = re.compile(r"[;\n]|\.(?=\s)")


def _files_block(text):
    """Text of a 'Files:' line or '## Files' header, plus the bullet
    lines after it; None when there is none."""
    lines = (text or "").split("\n")
    for i, ln in enumerate(lines):
        m = _FILES_HDR.match(ln)
        if m:
            block = [m.group(1) or ""]
            for nxt in lines[i + 1:]:
                if not re.match(r"^\s*[-*]\s", nxt):
                    break
                block.append(nxt)
            return "\n".join(block)
    return None


_INLINE = re.compile(r"\bfiles:[ \t]*([^\n]*)", re.I)
_SENT_END = re.compile(r"\.(?=\s|$)")


def _inline_files(text):
    """Text of an inline 'Files: ...' clause, up to the end of its
    sentence or line; None when there is none (#2498)."""
    m = _INLINE.search(text or "")
    return _SENT_END.split(m.group(1), 1)[0] if m else None


def plan_files(text):
    """Sorted set of repo paths in text. A "Files:" line wins when it
    names paths; else clauses saying "do not edit" are skipped. A path is kept when it starts
    with a known top directory (SHARED_INDEX paths are dropped), or has a file extension (tools/x is a
    script without one, so tools/ paths need no extension)."""
    block = _files_block(text)
    if block is None:
        block = _inline_files(text)  # line-start rule first (#2498)
    if block is not None:
        got = _paths(_keep_edits(block))  # same filter inside a block (#2348)
        if got:
            return got
    # drop paths in a clause that says not to touch them (#1667)
    return _paths(_keep_edits(text))


def _keep_edits(text):
    """text without the clauses that say "do not edit"."""
    return "\n".join(c for c in _CLAUSE.split(text or "")
                     if not _NOTOUCH.search(c))


def _paths(text):
    out = set()
    for m in _RX.finditer(text or ""):
        p = m.group(1).rstrip(".")
        if p.startswith("./"):
            p = p[2:]
        if "//" in p or ".." in p.split("/"):
            continue
        top = p.split("/")[0]
        # tools/ and tests/ hold extensionless scripts; elsewhere a
        # path without an extension is a directory, not a file, unless
        # it is a file in the repo (modules/ scripts, #3397).
        if top in _TOP and (top in ("tools", "tests") or _EXT.search(p)
                            or _is_script(p)):
            if not any(fnmatch.fnmatchcase(p, g) for g in SHARED_INDEX):
                out.add(p)
    return sorted(out)


def overlap(a, b):
    """Paths both lists name (exact match), sorted."""
    return sorted(set(a) & set(b))
