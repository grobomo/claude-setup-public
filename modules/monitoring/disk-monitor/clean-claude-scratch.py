#!/usr/bin/env python3
"""clean-claude-scratch.py: delete old Claude Code session scratch dirs,
gzip old transcripts, purge a big pip cache (#720, #1045, plan
wiki/plans/disk-under-70.md step 9).

  clean-claude-scratch.py [--dry-run] [--days 2] [--base DIR]
                          [--sessions DIR] [--projects DIR]
                          [--pip-cache DIR] [--pip-mb 50] [--pip-cmd CMD]

Claude Code keeps one scratch dir per session in
/tmp/claude-UID/PROJECT/SESSION-ID (seen on this server: the dir name
is the sessionId of ~/.claude/sessions/PID.json). They are never
removed, and 42 of them held about 0.7G (#719).

Deletes a dir only when ALL hold:
- it is exactly two levels below --base (default /tmp/claude-UID of
  the account that runs it), its name is a UUID, it is a real dir
  (not a symlink) owned by this account;
- the newest file in it (or the dir itself) is older than --days;
- its session is not running: no ~/.claude/sessions/PID.json with
  that sessionId whose PID is alive.
--dry-run prints the dirs it would delete and deletes nothing.
Output: one line per dir ("deleted DIR" / "would delete DIR"), then
"transcripts: ...", "pip cache: ...", and last
"scratch: N deleted, M MB" (or "would delete"). Exit 0; 2 on usage.

Transcripts (#1045): each ~/.claude/projects/**/*.jsonl that is a real
file (no symlink), owned by this account, not modified for --days
and not open by any process becomes X.jsonl.gz (same mtime), then
X.jsonl is removed. The copy goes to X.jsonl.gz.tmp first; if X.jsonl
changed meanwhile, the copy is dropped. An existing X.jsonl.gz is
never overwritten. Readers take both forms (gzip.open).

Pip cache: `pip cache purge` (PIP_CACHE_DIR is set to --pip-cache) when
the dir is over --pip-mb MB.
"""
import argparse
import glob
import gzip
import json
import os
import re
import shlex
import shutil
import stat
import subprocess
import sys
import time

UUID = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-"
                  r"[0-9a-f]{12}$")


def running_sessions(sdir):
    ids = set()
    for f in glob.glob(os.path.join(sdir, "*.json")):
        try:
            with open(f) as fh:
                d = json.load(fh)
            pid, sid = int(d["pid"]), str(d["sessionId"])
        except (OSError, ValueError, KeyError, TypeError):
            continue
        if os.path.exists(f"/proc/{pid}"):
            ids.add(sid)
    return ids


def newest_and_size(top):
    newest = os.lstat(top).st_mtime
    size = 0
    for d, _, files in os.walk(top):
        for name in files + [""]:
            try:
                st = os.lstat(os.path.join(d, name))
            except OSError:
                continue
            newest = max(newest, st.st_mtime)
            if name:
                size += st.st_size
    return newest, size


def open_files():
    """Real paths of every file open by a process we may inspect."""
    out = set()
    for fd in glob.glob("/proc/[0-9]*/fd/*"):
        try:
            out.add(os.path.realpath(os.readlink(fd)))
        except OSError:
            continue  # process gone, or not ours
    return out


def gzip_one(p, st):
    """Gzip p to p.gz keeping mtime; True when p was replaced."""
    gz, tmp = p + ".gz", p + ".gz.tmp"
    try:
        with open(p, "rb") as src, open(tmp, "xb") as raw, \
                gzip.GzipFile(fileobj=raw, mode="wb", mtime=0) as dst:
            shutil.copyfileobj(src, dst)
        now = os.lstat(p)
        if (now.st_mtime_ns, now.st_size) != (st.st_mtime_ns, st.st_size):
            raise OSError("changed while compressing")
        os.utime(tmp, ns=(st.st_atime_ns, st.st_mtime_ns))
        os.replace(tmp, gz)
        os.unlink(p)
        return True
    except OSError:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        return False


def gzip_transcripts(root, cutoff, dry):
    """(files done, bytes before, bytes after) for old *.jsonl."""
    n = before = after = 0
    busy = None
    for p in sorted(glob.glob(os.path.join(glob.escape(root), "**",
                                           "*.jsonl"), recursive=True)):
        try:
            st = os.lstat(p)
        except OSError:
            continue
        if (not stat.S_ISREG(st.st_mode) or st.st_uid != os.getuid()
                or st.st_mtime >= cutoff or os.path.lexists(p + ".gz")):
            continue
        if busy is None:
            busy = open_files()
        if os.path.realpath(p) in busy:
            continue
        if dry:
            n += 1
            before += st.st_size
            continue
        if gzip_one(p, st):
            n += 1
            before += st.st_size
            after += os.lstat(p + ".gz").st_size
    return n, before, after


def purge_pip_cache(cache, min_mb, dry, cmd):
    """Text for the pip line; runs `pip cache purge` when big."""
    size = 0
    for d, _, files in os.walk(cache):
        for name in files:
            try:
                size += os.lstat(os.path.join(d, name)).st_size
            except OSError:
                pass
    mb = size // 1048576
    if mb <= min_mb:
        return f"pip cache: {mb} MB, kept (limit {min_mb} MB)"
    if dry:
        return f"pip cache: {mb} MB, would purge"
    try:
        r = subprocess.run(
            shlex.split(cmd) + ["cache", "purge"],
            capture_output=True, text=True, timeout=300,
            env=dict(os.environ, PIP_CACHE_DIR=cache))
    except (OSError, subprocess.TimeoutExpired) as e:
        return f"pip cache: {mb} MB, purge failed ({e})"
    if r.returncode != 0:
        return f"pip cache: {mb} MB, purge failed (exit {r.returncode})"
    return f"pip cache: {mb} MB purged"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--days", type=float, default=2)
    ap.add_argument("--base", default=f"/tmp/claude-{os.getuid()}")
    ap.add_argument("--sessions",
                    default=os.path.expanduser("~/.claude/sessions"))
    ap.add_argument("--projects",
                    default=os.path.expanduser("~/.claude/projects"))
    ap.add_argument("--pip-cache",
                    default=os.path.expanduser("~/.cache/pip"))
    ap.add_argument("--pip-mb", type=int, default=50)
    ap.add_argument("--pip-cmd", default="python3 -m pip",
                    help="pip command (tests use a fake)")
    a = ap.parse_args()
    if a.days < 1:
        sys.exit("clean-claude-scratch: --days must be at least 1")
    live = running_sessions(a.sessions)
    cutoff = time.time() - a.days * 86400
    real_base = os.path.realpath(a.base)
    n = total = 0
    for p in sorted(glob.glob(os.path.join(glob.escape(a.base), "*", "*"))):
        name = os.path.basename(p)
        try:
            st = os.lstat(p)
        except OSError:
            continue
        # Symlinks at either level could point outside base: skip.
        if (not UUID.match(name) or os.path.islink(p)
                or os.path.islink(os.path.dirname(p))
                or os.path.dirname(os.path.dirname(os.path.realpath(p)))
                != real_base
                or not os.path.isdir(p) or st.st_uid != os.getuid()
                or name in live):
            continue
        newest, size = newest_and_size(p)
        if newest >= cutoff:
            continue
        if a.dry_run:
            print(f"would delete {p}")
        else:
            shutil.rmtree(p, ignore_errors=True)
            print(f"deleted {p}")
        n += 1
        total += size
    tn, tb, ta = gzip_transcripts(a.projects, cutoff, a.dry_run)
    verb = "would gzip" if a.dry_run else "gzipped"
    print(f"transcripts: {tn} {verb}, {tb // 1048576} MB"
          + ("" if a.dry_run else f" -> {ta // 1048576} MB"))
    print(purge_pip_cache(a.pip_cache, a.pip_mb, a.dry_run, a.pip_cmd))
    verb = "would delete" if a.dry_run else "deleted"
    print(f"scratch: {n} {verb}, {total // 1048576} MB")


if __name__ == "__main__":
    main()
