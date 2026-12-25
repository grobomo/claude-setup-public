"""Append-only hash-chained log (#3092). Each line is JSON with
"prev" (hash of the previous line text) and "data"."""
import hashlib, json, os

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


def verify(path):
    """Return (ok, bad_line_number or None). Line numbers start at 1."""
    prev = GENESIS
    for n, line in enumerate(_lines(path), 1):
        try:
            if json.loads(line)["prev"] != prev:
                return False, n
        except (ValueError, KeyError, TypeError):
            return False, n
        prev = _hash(line)
    return True, None
