"""merge_lock: the one merge lock every merger shares (#1363, #1342 phase 2a).

Two mergers with no shared lock starve the slower one: the sweep
merged every tick while a hand-merge train waited for CI and then
found "main moved" (12-18). Take this lock around the final
check-and-merge step only (never around a CI wait).

  path()            the lock file, for shell users: flock FILE ...
  hold(wait)        context manager: yields True when held, False when
                    busy (wait=0: non-blocking; wait=N: up to N seconds)

Shell: python3 -I tools/merge_lock.py prints the path.
"""
import contextlib
import fcntl
import os
import time


def path():
    base = os.environ.get("XDG_STATE_HOME") or os.path.expanduser(
        "~/.local/state")
    return os.path.join(base, "claude-setup", "merge.lock")


@contextlib.contextmanager
def hold(wait=0):
    p = path()
    os.makedirs(os.path.dirname(p), exist_ok=True)
    fd = os.open(p, os.O_RDWR | os.O_CREAT, 0o600)
    try:
        end = time.monotonic() + wait
        while True:
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                if time.monotonic() >= end:
                    yield False
                    return
                time.sleep(0.5)
        yield True  # closing fd below releases the lock
    finally:
        os.close(fd)


if __name__ == "__main__":
    print(path())
