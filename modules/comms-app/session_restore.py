"""session_restore.py: make a Claude Code chat resumable (#1638).

clean-claude-scratch.py (#1045) gzips transcripts idle for 2+ days, but
`claude --resume SID` reads only SID.jsonl. ensure_resumable() puts the
plain file back before a resume.
"""
import gzip
import os
import re
import shutil
import stat

UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")


def project_dir(cwd, projects=None):
    """Claude Code's transcript dir for cwd: every non-alphanumeric
    char of the real path becomes '-'."""
    base = projects or os.path.join(
        os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"), "projects")
    return os.path.join(base, re.sub(r"[^a-zA-Z0-9]", "-", os.path.realpath(cwd)))


def ensure_resumable(sid, cwd, projects=None):
    """True if SID.jsonl exists afterwards (restored from .jsonl.gz if
    needed); False if there is nothing to resume. Refuses symlinks and
    never raises."""
    if not UUID.fullmatch(sid or ""):
        return False
    d = project_dir(cwd, projects)
    plain, gz = os.path.join(d, sid + ".jsonl"), os.path.join(d, sid + ".jsonl.gz")
    try:
        if os.path.lexists(plain):
            return stat.S_ISREG(os.lstat(plain).st_mode)
        if not os.path.lexists(gz) or not stat.S_ISREG(os.lstat(gz).st_mode):
            return False
        tmp = plain + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        try:
            with os.fdopen(fd, "wb") as out, gzip.open(gz, "rb") as src:
                shutil.copyfileobj(src, out)
            os.rename(tmp, plain)
        except BaseException:
            try:
                os.unlink(tmp)
            except OSError:
                pass
            raise
        os.unlink(gz)
        os.utime(plain)  # now: the cleaner will not re-gzip it at once
        return True
    except (OSError, EOFError):
        return False
