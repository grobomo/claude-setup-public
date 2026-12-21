"""dropdir (#1793, plan rebuild-phase-2 step 5): how a root step may read a file from the
account-owned drop directory (spool). Root never trusts it: list the directory, and open a
file only if it is a regular file owned by the account, under 1 MB, opened with O_NOFOLLOW
and checked with fstat on the open fd (no swap between check and read).
"""
import os, stat

MAX_BYTES = 1 << 20


def read_dropped(path, uid):
    """Return the file's bytes, or raise ValueError saying why it was refused."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)  # NONBLOCK: a FIFO cannot hang us
    except OSError as e:
        raise ValueError("cannot open: %s" % type(e).__name__)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise ValueError("not a regular file")
        if st.st_uid != uid:
            raise ValueError("not owned by the account")
        if st.st_size >= MAX_BYTES:
            raise ValueError("too big")
        return os.read(fd, MAX_BYTES)
    finally:
        os.close(fd)
