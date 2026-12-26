"""Append-only hash-chained log (#3092). Each line is JSON with
"prev" (hash of the previous line text) and "data"."""
import hashlib, json, os, re

GENESIS = "0" * 64


def _hash(line):
    return hashlib.sha256(line.encode("utf-8")).hexdigest()


def _lines(path):
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8") as f:
        return [l.rstrip("\n") for l in f if l.strip()]


def append(path, data):
    """Add one entry; return its line."""
    lines = _lines(path)
    prev = _hash(lines[-1]) if lines else GENESIS
    line = json.dumps({"prev": prev, "data": data}, sort_keys=True,
                      separators=(",", ":"))
    with open(path, "a", encoding="utf-8") as f:
        f.write(line + "\n")
    return line


def verify(path, start=GENESIS):
    """Return (ok, bad_line_number or None). Line numbers start at 1.
    start is the expected prev of the first line."""
    prev = start
    for n, line in enumerate(_lines(path), 1):
        try:
            if json.loads(line)["prev"] != prev:
                return False, n
        except (ValueError, KeyError, TypeError):
            return False, n
        prev = _hash(line)
    return True, None


# Segments (#3200, wiki/plans/pain-chain-rotation.md): chain-NNNN.log, the
# highest number is active. A full file is never renamed or touched; the next
# file's first line has prev = hash of the last line of the full one.
SEG_LIMIT = 10000
_SEG = re.compile(r"^chain-(\d{4})\.log$")


def seg_name(n):
    return "chain-%04d.log" % n


def segments(d):
    """Sorted segment numbers found in directory d."""
    if not os.path.isdir(d):
        return []
    return sorted(int(m.group(1)) for m in map(_SEG.match, os.listdir(d)) if m)


def start_segment(d, n, prev, data):
    """Create segment n with O_CREAT|O_EXCL, mode 0640, and write its first
    line. Raises FileExistsError if the file exists (never overwrites)."""
    line = json.dumps({"prev": prev, "data": data}, sort_keys=True,
                      separators=(",", ":"))
    fd = os.open(os.path.join(d, seg_name(n)),
                 os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o640)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(line + "\n")
    return line


def append_segment(d, data, limit=SEG_LIMIT):
    """Append one entry to the active segment of d; when it has limit lines,
    start the next segment. Return the line."""
    segs = segments(d)
    if not segs:
        return start_segment(d, 1, GENESIS, data)
    n = segs[-1]
    path = os.path.join(d, seg_name(n))
    lines = _lines(path)
    if len(lines) < limit:
        return append(path, data)
    first = dict(data, segment=n + 1, sealed=seg_name(n),
                 sealed_lines=len(lines))
    return start_segment(d, n + 1, _hash(lines[-1]), first)


def verify_dir(d):
    """Check all segments in order. Return (ok, (segment_number, line) or
    None); the first line of a segment must continue the one before."""
    prev = GENESIS
    for n in segments(d):
        path = os.path.join(d, seg_name(n))
        ok, bad = verify(path, prev)
        if not ok:
            return False, (n, bad)
        lines = _lines(path)
        if lines:
            prev = _hash(lines[-1])
    return True, None
