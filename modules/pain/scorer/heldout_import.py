"""Import new held-out scenario files from the inbox (#3199, plan H3).
usage: python3 -I heldout_import.py INBOX STORE
Copies each regular file in INBOX whose sha256 is not in STORE/seen.txt to
STORE/active/HASH.json, or to STORE/rejected/HASH when the format check
fails. The hash goes into seen.txt either way, so a file is handled once.
Never changes INBOX. Prints only counts, never a name or text."""
import hashlib
import json
import os
import sys

MIN_TOKEN = 16


def good(raw):
    """A scenario: JSON object with a text `sensor` and a `token`."""
    try:
        d = json.loads(raw.decode("utf-8"))
    except ValueError:
        return False
    if not isinstance(d, dict):
        return False
    tok = d.get("token")
    return (isinstance(d.get("sensor"), str) and d["sensor"] != ""
            and isinstance(tok, str) and len(tok) >= MIN_TOKEN)


def _write(path, raw):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(raw)


def run(inbox, store):
    for sub in ("active", "rejected"):
        os.makedirs(os.path.join(store, sub), mode=0o700, exist_ok=True)
    seen_path = os.path.join(store, "seen.txt")
    try:
        with open(seen_path, encoding="ascii") as f:
            seen = set(f.read().split())
    except FileNotFoundError:
        seen = set()
    n_imp = n_rej = n_old = 0
    for name in sorted(os.listdir(inbox)):
        p = os.path.join(inbox, name)
        if os.path.islink(p) or not os.path.isfile(p):
            continue
        with open(p, "rb") as f:
            raw = f.read()
        h = hashlib.sha256(raw).hexdigest()
        if h in seen:
            n_old += 1
            continue
        if good(raw):
            _write(os.path.join(store, "active", h + ".json"), raw)
            n_imp += 1
        else:
            _write(os.path.join(store, "rejected", h), raw)
            n_rej += 1
        seen.add(h)
        with open(seen_path, "a", encoding="ascii") as f:
            f.write(h + "\n")
    return n_imp, n_rej, n_old


def main(argv):
    if len(argv) != 3 or not os.path.isdir(argv[1]):
        print("usage: heldout_import.py INBOX STORE", file=sys.stderr)
        return 2
    try:
        a, r, o = run(argv[1], argv[2])
    except OSError as e:
        print("heldout_import: %s" % type(e).__name__, file=sys.stderr)
        return 2
    print("imported %d rejected %d seen %d" % (a, r, o))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
