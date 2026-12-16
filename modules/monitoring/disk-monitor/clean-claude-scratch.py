#!/usr/bin/env python3
"""clean-claude-scratch.py: delete old Claude Code session scratch dirs
(#720, plan wiki/plans/disk-under-70.md step 9).

  clean-claude-scratch.py [--dry-run] [--days 2] [--base DIR]
                          [--sessions DIR]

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
"scratch: N deleted, M MB" (or "would delete"). Exit 0; 2 on usage.
"""
import argparse
import glob
import json
import os
import re
import shutil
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


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--days", type=float, default=2)
    ap.add_argument("--base", default=f"/tmp/claude-{os.getuid()}")
    ap.add_argument("--sessions",
                    default=os.path.expanduser("~/.claude/sessions"))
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
    verb = "would delete" if a.dry_run else "deleted"
    print(f"scratch: {n} {verb}, {total // 1048576} MB")


if __name__ == "__main__":
    main()
