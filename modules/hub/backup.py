#!/usr/bin/env python3
"""Online backup and restore of the hub database (#1767).

Uses SQLite's online backup API (safe while a writer runs), never a plain
file copy: in WAL mode the newest commits live in the -wal file.
Usage: backup.py backup SRC DST | backup.py restore BACKUP DST
"""
import os, sqlite3, subprocess, sys


class BackupError(Exception):
    pass


def _fsync_path(path):
    fd = os.open(path, os.O_RDONLY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def _copy(src, dst):
    """Copy src to dst with the online backup API; dst appears only when complete and checked."""
    if not os.path.exists(src):
        raise BackupError("no such database: %s" % src)
    tmp = "%s.tmp-%d" % (dst, os.getpid())
    s = sqlite3.connect("file:%s?mode=ro" % src, uri=True, timeout=5)
    d = sqlite3.connect(tmp)
    try:
        s.backup(d)
        d.execute("PRAGMA journal_mode=DELETE")
        res = d.execute("PRAGMA integrity_check").fetchone()[0]
        if res != "ok":
            raise BackupError("integrity_check failed: %s" % res)
        last = d.execute("SELECT COALESCE(MAX(id),0) FROM event").fetchone()[0]
    except BaseException:
        d.close()
        s.close()
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise
    d.close()
    s.close()
    _fsync_path(tmp)
    os.rename(tmp, dst)
    _fsync_path(os.path.dirname(os.path.abspath(dst)))
    return last


def read_epoch(db):
    """Epoch from the hub's fence table (#2070); 0 while the table is absent."""
    c = sqlite3.connect("file:%s?mode=ro" % db, uri=True, timeout=5)
    try:
        row = c.execute("SELECT epoch FROM fence").fetchone()
        return int(row[0]) if row else 0
    except sqlite3.Error:
        return 0
    finally:
        c.close()


def _log(level, kind, subject, msg):
    """One master-log line (#2970). Best effort: never raises, never changes the result."""
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "hub", kind, str(level), subject, msg[:200]],
                       stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=20)
    except BaseException as e:
        if isinstance(e, (KeyboardInterrupt, SystemExit)):
            raise


def backup(src, dst):
    """Returns the last event id in the copy. Writes hub.backup.done / hub.backup.failed."""
    name = os.path.basename(dst)
    try:
        last = _copy(src, dst)
    except Exception as e:
        _log(2, "hub.backup.failed", name, "%s: %s" % (type(e).__name__, e))
        raise
    _log(1, "hub.backup.done", name, "last_event_id=%d" % last)
    return last


def restore(backup_file, dst):
    """Restore into a path that does not exist yet (never overwrites a live db)."""
    if os.path.exists(dst):
        raise BackupError("refusing to overwrite %s" % dst)
    return _copy(backup_file, dst)


def main(argv):
    if len(argv) != 4 or argv[1] not in ("backup", "restore"):
        print(__doc__.strip().splitlines()[-1], file=sys.stderr)
        return 2
    try:
        last = (backup if argv[1] == "backup" else restore)(argv[2], argv[3])
    except BackupError as e:
        print("backup.py: %s" % e, file=sys.stderr)
        return 1
    print("ok last_event_id=%d" % last)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
