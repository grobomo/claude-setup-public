"""Deadman alert channels (#1784, plan rebuild-phase-2 step 3).

One interface: Channel.send(kind, text, key) returns normally on success and
raises on failure. kind is "alert" or "recovered"; key names the outage, so a
repeated send of the same message is harmless. Only the file backend exists
here (a directory of files: tests, and a last-resort local record). The
GitHub and ntfy backends are step 3b; they plug into parse_channels().

Spec string (env DEADMAN_CHANNELS): comma separated "file:DIR" entries.
"""
import os


def write_atomic(path, text):
    """Temp file, fsync, rename: a reader never sees half a file."""
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write(text)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


class Channel:
    name = "channel"

    def send(self, kind, text, key):
        raise NotImplementedError


class FileChannel(Channel):
    """Writes DIR/KIND-KEY.txt (temp file then rename). Same key twice: same file."""

    def __init__(self, directory):
        self.dir = directory
        self.name = "file:" + directory

    def send(self, kind, text, key):
        os.makedirs(self.dir, exist_ok=True)
        path = os.path.join(self.dir, "%s-%s.txt" % (kind, key))
        write_atomic(path, text + "\n")


def parse_channels(spec):
    out = []
    for part in (spec or "").split(","):
        part = part.strip()
        if not part:
            continue
        scheme, _, arg = part.partition(":")
        if scheme == "file" and arg:
            out.append(FileChannel(arg))
        else:
            raise ValueError("unknown channel %r" % part)
    return out


def deliver(channels, kind, text, key, only=None):
    """Send on every channel (or only the names in `only`); one failure never
    stops the others. Returns {name: error text or None}."""
    result = {}
    for ch in channels:
        if only is not None and ch.name not in only:
            continue
        try:
            ch.send(kind, text, key)
            result[ch.name] = None
        except Exception as e:  # noqa: BLE001 - any failure must leave the other channels alone
            result[ch.name] = "%s: %s" % (type(e).__name__, e)
    return result
