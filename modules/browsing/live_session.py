"""Per-session live browser frames (#3918, part of #3854).

start(agent, card) makes a folder SESSIONS/<id>/ with meta.json.
write_frame(jpeg) swaps live.jpg in atomically. end() marks the
session ended (also at interpreter exit). meta.json holds the owner
pid; start() deletes live.jpg of a killed run's folder (#4152).
Stdlib only.
"""
import atexit
import json
import os
import re
import tempfile
import time
import uuid


def state_dir():
    """Sessions root; LIVE_SESSIONS_DIR overrides (tests)."""
    d = os.environ.get("LIVE_SESSIONS_DIR")
    if d:
        return d
    return os.path.join(os.path.expanduser("~"), ".local", "state",
                        "claude-setup", "browser", "live-sessions")


def _slug(text):
    return re.sub(r"[^A-Za-z0-9_-]", "-", str(text))[:40] or "x"


def _atomic_write(path, data):
    d = os.path.dirname(path)
    fd, tmp = tempfile.mkstemp(dir=d, prefix=".tmp-")
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        os.chmod(tmp, 0o644)
        os.replace(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise


class Session:
    def __init__(self, folder, meta):
        self.folder = folder
        self.meta = meta
        self.ended = False

    def _save_meta(self):
        data = json.dumps(self.meta, sort_keys=True).encode()
        _atomic_write(os.path.join(self.folder, "meta.json"), data)

    def write_frame(self, jpeg_bytes):
        _atomic_write(os.path.join(self.folder, "live.jpg"),
                      bytes(jpeg_bytes))

    def end(self):
        if self.ended:
            return
        self.ended = True
        self.meta["ended"] = True
        self.meta["end_time"] = time.time()
        self._save_meta()


def _pid_gone(pid):
    """True only when the process is certainly gone (ESRCH)."""
    if not isinstance(pid, int) or isinstance(pid, bool) or pid <= 0:
        return False
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return True
    except Exception:
        return False
    return False


def _sweep(root):
    """Delete live.jpg of sessions whose owner was killed (#4152): meta
    says not ended and its pid is gone. Never raises."""
    try:
        names = os.listdir(root)
    except Exception:
        return
    for n in names:
        try:
            d = os.path.join(root, n)
            with open(os.path.join(d, "meta.json")) as f:
                m = json.load(f)
            if m.get("ended") is False and _pid_gone(m.get("pid")):
                os.unlink(os.path.join(d, "live.jpg"))
        except Exception:
            pass


def start(agent, card):
    root = state_dir()
    os.makedirs(root, mode=0o755, exist_ok=True)
    _sweep(root)
    sid = "%s-%s-%d-%s" % (_slug(agent), _slug(card),
                           int(time.time()), uuid.uuid4().hex[:6])
    folder = os.path.join(root, sid)
    os.mkdir(folder, 0o755)
    s = Session(folder, {"agent": str(agent), "card": str(card),
                         "start_time": time.time(), "ended": False,
                         "pid": os.getpid()})
    s._save_meta()
    atexit.register(s.end)
    return s
