"""atomic_write: replace a state file all at once, or not at all (#1102).

open(path, "w") empties the file FIRST, then writes. If the write
fails (disk full, crash, kill), the next run reads an empty or half
file: a lost cursor, a repeat alert, a JSON crash (#1095, #1049).

write_atomic(path, data) writes a new file in the same folder,
fsyncs it, then os.replace()s it over path. os.replace is atomic on
POSIX: readers see the old file or the new one, never a half one.
On any error the temp file is removed, path is untouched, and the
error is raised (same as open() would), so callers keep their
error handling.

- data: str (written as UTF-8 unless encoding= says otherwise) or
  bytes.
- Permissions: like open(path, "w") for a new file (0666 minus the
  umask); an existing file keeps its mode. mode=0o600 (#2915) sets
  exactly that mode, new or existing, whatever the umask.
- Temp name: .NAME.PID.RANDOM.tmp, opened with O_EXCL, so two
  writers never share a temp file.

Scripts under modules/ import it the same way as board_repo:
    sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "tools"))
    from atomic_write import write_atomic
"""
import os
import stat


def write_atomic(path, data, encoding="utf-8", mode=None):
    if isinstance(data, str):
        data = data.encode(encoding)
    d, base = os.path.split(os.path.abspath(path))
    tmp = os.path.join(d, ".%s.%d.%s.tmp"
                       % (base, os.getpid(), os.urandom(4).hex()))
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o666)
    try:
        if mode is not None:
            os.fchmod(fd, mode)
        else:
            try:
                os.fchmod(fd, stat.S_IMODE(os.stat(path).st_mode))
            except FileNotFoundError:
                pass
        view = memoryview(data)
        while view:
            view = view[os.write(fd, view):]
        os.fsync(fd)
        os.close(fd)
        fd = -1
        os.replace(tmp, path)
    except BaseException:
        if fd >= 0:
            os.close(fd)
        try:
            os.remove(tmp)
        except OSError:
            pass
        raise
    try:  # make the rename itself survive a power cut
        dfd = os.open(d, os.O_RDONLY)
        try:
            os.fsync(dfd)
        finally:
            os.close(dfd)
    except OSError:
        pass
