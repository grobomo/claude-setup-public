#!/bin/sh
# install-pain-heldout-inbox.sh (#3224, R8b of
# wiki/plans/pain-heldout-weekly.md, part of #1728).
# Not run by CI; a later gsu card applies it.
#
# Usage: sh install-pain-heldout-inbox.sh [--root DIR] [--dry-run]
# Copies pain-heldout.tmpfiles.conf to
# DIR/etc/tmpfiles.d/pain-heldout.tmpfiles.conf (0644, root:root),
# then runs systemd-tmpfiles --create on it. A file that already
# matches is left alone, so a second run changes nothing.
#  --root DIR  path prefix (tests); skips chown and tmpfiles.
#  --dry-run   skips chown and tmpfiles, prints them instead.
# Without --root it must run as root.
set -eu
R=; DRY=
while [ "$#" -gt 0 ]; do
  case $1 in
    --root) [ "$#" -ge 2 ] || { echo "--root needs DIR" >&2; exit 2; }
            R=${2%/}; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    *) echo "Usage: $0 [--root DIR] [--dry-run]" >&2; exit 2 ;;
  esac
done
if [ -z "$R" ] && [ "$(id -u)" != 0 ]; then
  echo "Run as root, or use --root DIR." >&2; exit 1
fi
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$HERE/pain-heldout.tmpfiles.conf
DD=$R/etc/tmpfiles.d
DST=$DD/pain-heldout.tmpfiles.conf
[ -f "$SRC" ] || { echo "Missing $SRC" >&2; exit 1; }
# Refuse symlinks (decision 0069): a root write must not follow one.
for p in "$SRC" "$DD" "$DST"; do
  if [ -L "$p" ]; then echo "refused: $p is a symlink" >&2; exit 1; fi
done
mkdir -p "$DD"
if [ -f "$DST" ] && cmp -s "$SRC" "$DST" && [ "$(stat -c %a "$DST")" = 644 ]; then
  echo "unchanged: $DST"
else
  install -m 0644 "$SRC" "$DST.tmp"
  mv "$DST.tmp" "$DST"
  echo "installed: $DST"
fi
if [ -n "$R" ] || [ -n "$DRY" ]; then
  echo "skipped: chown root:root $DST"
  echo "skipped: systemd-tmpfiles --create $DST"
else
  chown root:root "$DST"
  systemd-tmpfiles --create "$DST"
fi
echo "Done: pain held-out inbox"
