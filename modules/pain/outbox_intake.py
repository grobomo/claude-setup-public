"""Responder outbox intake (#2302, Phase 3 step 6b). Stdlib only.

The main user's outbox holds one file per signal: NAME.json = {"key", "body"}
(contract from step 6a, at most 64 KiB). `drain(outbox_dir, spool_dir)` moves
each good file into spool.jsonl with spool.append(key, body), then deletes it
(or moves it to done/ if the outbox is not deletable). The file text is
untrusted data: it is read as bytes and decoded with errors=replace.

Refused with a log line on stderr, never a crash, the rest still drains:
a symlink or other non-regular file, a file over 64 KiB, bad JSON, a missing
or empty key, a body that is not an object, and a body whose source starts with
pain.responder (no faking self-pain). A refused file is left in place.
A key already in spool.jsonl is not stored twice (the file is still removed).
Not wired into responder.py yet (follow-up after #2300).

usage: python3 -I modules/pain/outbox_intake.py OUTBOX_DIR [SPOOL_DIR]
prints "stored N, replayed N, refused N".
"""
import json, os, stat, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import spool  # noqa: E402

MAX_BYTES = 64 * 1024


def _log(name, why):
    print("pain-outbox: refused %s: %s" % (name, why), file=sys.stderr)


def _load(path):
    """Return (key, body, None) or (None, None, reason)."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except OSError as e:
        return None, None, "cannot open (%s)" % (e.strerror or "error")
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            return None, None, "not a regular file"
        if st.st_size > MAX_BYTES:
            return None, None, "over %d bytes" % MAX_BYTES
        with os.fdopen(fd, "rb", closefd=False) as f:
            raw = f.read(MAX_BYTES + 1)
    finally:
        os.close(fd)
    if len(raw) > MAX_BYTES:
        return None, None, "over %d bytes" % MAX_BYTES
    try:
        obj = json.loads(raw.decode("utf-8", errors="replace"))
    except ValueError:
        return None, None, "bad JSON"
    if not isinstance(obj, dict):
        return None, None, "not a JSON object"
    key, body = obj.get("key"), obj.get("body")
    if not isinstance(key, str) or not key:
        return None, None, "missing key"
    if not isinstance(body, dict):
        return None, None, "missing body"
    src = body.get("source")
    if isinstance(src, str) and src.startswith(spool.SELF_SOURCE):
        return None, None, "source %s is self-pain" % spool.SELF_SOURCE
    return key, body, None


def _remove(outbox, name):
    path = os.path.join(outbox, name)
    try:
        os.unlink(path)
        return
    except OSError:
        pass
    done = os.path.join(outbox, "done")
    os.makedirs(done, exist_ok=True)
    os.replace(path, os.path.join(done, name))


def drain(outbox_dir, spool_dir):
    """Returns (stored, replayed, refused)."""
    stored = replayed = refused = 0
    try:
        names = sorted(os.listdir(outbox_dir))
    except OSError as e:
        print("pain-outbox: cannot list outbox: %s" % e.strerror, file=sys.stderr)
        return 0, 0, 0
    seen = {e.get("key") for e in spool._read(os.path.join(spool_dir, "spool.jsonl"))}
    for name in names:
        if not name.endswith(".json"):
            continue
        path = os.path.join(outbox_dir, name)
        if os.path.islink(path):
            _log(name, "symlink")
            refused += 1
            continue
        if os.path.isdir(path):
            continue  # a subdir such as done/
        key, body, why = _load(path)
        if why:
            _log(name, why)
            refused += 1
            continue
        if key in seen:
            replayed += 1
        else:
            spool.append(key, body, spool_dir)
            seen.add(key)
            stored += 1
        try:
            _remove(outbox_dir, name)
        except OSError as e:
            print("pain-outbox: cannot remove %s: %s" % (name, e.strerror), file=sys.stderr)
    return stored, replayed, refused


def main(argv):
    if not argv or len(argv) > 2:
        print(__doc__.split("usage:")[1].strip().splitlines()[0], file=sys.stderr)
        return 2
    s, r, x = drain(argv[0], argv[1] if len(argv) > 1 else spool.default_dir())
    print("stored %d, replayed %d, refused %d" % (s, r, x))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
