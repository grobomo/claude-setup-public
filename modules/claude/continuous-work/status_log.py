"""status_log.py - per-agent status history (#3896, user #3875).

record-claude-status.py keeps only the latest step and task line.
This module appends each update to STATE_DIR/status-log/NAME.log:

    2026-12-28 10:00:00 UTC  Reading the code
    2026-12-28 10:00:05 UTC  *** TASK: #3896 Writing tests ***

Multi-process writes: two hook processes of one agent may write at
once. The Python logging cookbook says logging to one file from
several processes "is not supported" and RotatingFileHandler is not
safe for it ("Logging to a single file from multiple processes",
https://docs.python.org/3/howto/logging-cookbook.html). So no
logging module: each write takes an exclusive flock(2) on NAME.lock
(https://docs.python.org/3/library/fcntl.html#fcntl.flock), checks
the size, rotates if needed, then appends one line with O_APPEND
(open(2): each write goes to the end of the file).

Rotation by size, MAX_BYTES (1 MB) x KEEP (5) files: NAME.log plus
NAME.log.1 .. NAME.log.4. Why size, not time: an idle agent writes
nothing and a busy one writes a lot; 1 MB holds roughly 10,000 lines
(about a busy day), 5 MB per agent bounds the disk use.

Never raises: a status log must not break or slow the hook.
"""
import fcntl
import os
import time

MAX_BYTES = 1_000_000
KEEP = 5


def log_dir(state_dir):
    d = os.path.join(state_dir, "status-log")
    os.makedirs(d, mode=0o700, exist_ok=True)
    return d


def _rotate(path, keep):
    for i in range(keep - 1, 0, -1):
        src = path if i == 1 else f"{path}.{i - 1}"
        if os.path.exists(src):
            os.replace(src, f"{path}.{i}")


def write(state_dir, name, text, max_bytes=None, keep=None):
    """Append 'YYYY-MM-DD HH:MM:SS TZ  text' to NAME.log. True = ok."""
    max_bytes = MAX_BYTES if max_bytes is None else max_bytes
    keep = KEEP if keep is None else keep
    try:
        d = log_dir(state_dir)
        path = os.path.join(d, name + ".log")
        line = time.strftime("%Y-%m-%d %H:%M:%S %Z") + "  " + " ".join(
            str(text).split()) + "\n"
        lock = os.open(os.path.join(d, name + ".lock"),
                       os.O_WRONLY | os.O_CREAT, 0o600)
        try:
            fcntl.flock(lock, fcntl.LOCK_EX)
            try:
                if os.path.getsize(path) + len(line) > max_bytes:
                    _rotate(path, keep)
            except OSError:
                pass  # no log yet
            fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND,
                         0o600)
            try:
                os.write(fd, line.encode("utf-8", "replace"))
            finally:
                os.close(fd)
        finally:
            os.close(lock)  # closing releases the flock
        return True
    except OSError:
        return False


def task_marker(task):
    """The line for a task change; "" = cleared."""
    return f"*** TASK: {task or '(none)'} ***"
