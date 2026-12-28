# 0268: Status log rotation: 1 MB x 5 files, O_APPEND plus flock
<!-- Index: 0268 Status log rotation: 1 MB x 5 files, O_APPEND plus flock || #3896 #3897 -->
Topics: monitoring workers

Status: accepted (records the design merged in #3896, PR #3502).

## Context

The per-agent status log (`STATE_DIR/status-log/NAME.log`, user #3875) appends one line per status step and task change. Two hook processes of the same agent can write at the same moment. The log must be bounded on disk and must never break or slow the hook. How to read it: wiki/howto/read-agent-status-log.md.

## Options

1. Python `logging` with `RotatingFileHandler`.
2. Own writer: exclusive `flock(2)` on `NAME.lock`, size check and rotate, then one `os.write` on a file opened with `O_APPEND`.
3. Time-based rotation (one file per day).

## Choice

Option 2, rotating by size: `MAX_BYTES = 1_000_000`, `KEEP = 5` (`NAME.log` plus `NAME.log.1` .. `.4`).

## Why

- Option 1 is unsafe here: the Python logging cookbook says logging to a single file from multiple processes is not supported, and the rotating handlers can lose or mangle data when several processes rotate (https://docs.python.org/3/howto/logging-cookbook.html, "Logging to a single file from multiple processes").
- Option 2: `fcntl.flock` takes a lock shared by all processes that lock the same file (https://docs.python.org/3/library/fcntl.html#fcntl.flock, flock(2)), so check-rotate-append is one step for all writers. `O_APPEND` moves the offset to the end before each write (open(2), https://man7.org/linux/man-pages/man2/open.2.html), so a line is never written over another. Closing the lock fd releases the lock, also when the process dies.
- Size, not time (option 3): an idle agent writes nothing and a busy one a lot; 1 MB is roughly 10,000 lines (about a busy day), and 5 files bound the disk use at about 5 MB per agent. Time rotation would leave many empty files and no size bound.
- Errors return False and are never raised, so a full disk or bad permission cannot fail the hook.

## Consequences

- A reader must join the files oldest first (`.4` .. `.1`, then `NAME.log`); the how-to shows the commands.
- History older than about 5 MB per agent is lost; an RCA on older events needs the git log and PR record.
- Changing the numbers is a one-line change in `status_log.py`; write a new record that supersedes this one.
