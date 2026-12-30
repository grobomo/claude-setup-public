#!/bin/sh
# set-transcript-retention.sh: cap how long Claude Code keeps
# transcripts under ~/.claude/projects (#4150, part of #1728).
#
#   sh set-transcript-retention.sh [HOME_DIR]   (default: $HOME)
#
# 1. Sets cleanupPeriodDays (default 7) in HOME_DIR/.claude/
#    settings.json, only when absent (an owner's value is kept).
#    Claude Code itself deletes .jsonl transcripts older than that.
# 2. Deletes leftover *.jsonl.gz under .claude/projects older than
#    the same number of days: the docs list only .jsonl and related
#    paths as cleaned, so gzipped copies are not covered.
# Env: TRANSCRIPT_DAYS=N overrides the 7. Exit 0 ok, 1 bad
# settings.json (left alone), 2 usage.
set -eu
H=${1:-$HOME}
N=${TRANSCRIPT_DAYS:-7}
case $N in ''|*[!0-9]*|0) echo "bad TRANSCRIPT_DAYS: $N" >&2; exit 2;; esac
[ -d "$H" ] || { echo "no such dir: $H" >&2; exit 2; }
mkdir -p "$H/.claude"
rc=0
python3 -I -c '
import json, os, sys, tempfile
p, n = sys.argv[1], int(sys.argv[2])
if os.path.islink(p):
    print("WARNING: %s is a symlink; left alone" % p); sys.exit(1)
try:
    d = json.load(open(p)) if os.path.exists(p) else {}
    if not isinstance(d, dict): raise ValueError
except (ValueError, OSError):
    print("WARNING: %s is not usable JSON; left alone" % p); sys.exit(1)
if "cleanupPeriodDays" in d:
    sys.exit(0)
d["cleanupPeriodDays"] = n
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(p), prefix=".settings-")
with os.fdopen(fd, "w") as f:
    json.dump(d, f, indent=2); f.write("\n")
os.replace(tmp, p)
print("set-transcript-retention: cleanupPeriodDays=%d in %s" % (n, p))
' "$H/.claude/settings.json" "$N" || rc=1
if [ -d "$H/.claude/projects" ]; then
    find "$H/.claude/projects" -type f -name '*.jsonl.gz' -mtime "+$N" -delete
fi
exit $rc
