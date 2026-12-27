#!/bin/sh
# Root uninstall of the console runner box (#3531, pin of #1199).
# Undoes install-console-runner.sh (#1304). Run ONLY through a gsu
# window (wiki/howto/approval-queue-gsu.md).
#
# Removes, all idempotent (a second run exits 0):
#   /var/lib/console-runner    state dir (sessions, credential file)
#   /etc/console-runner        pinned image conf
#   /usr/local/lib/console-runner   code copy
#   user console-runner (and its same-name group)
# Refuses (exit 1, nothing removed) if any of those paths, or any
# parent below the root, is a symlink.
#
# Usage: uninstall-console-runner.sh [--dry-run]
# Test mode: CR_ROOT=/tmp/dir puts every path under that dir and skips
# userdel, so tests need no root. --dry-run prints and removes nothing.
set -eu
NAME=uninstall-console-runner
ROOT=${CR_ROOT:-}
USERN=console-runner
DRY=0
case "${1:-}" in
  "") : ;;
  --dry-run) DRY=1 ;;
  *) echo "usage: $NAME.sh [--dry-run]" >&2; exit 2 ;;
esac
die() { echo "$NAME: $*" >&2; exit 1; }
if [ -z "$ROOT" ] && [ "$DRY" = 0 ] && [ "$(id -u)" -ne 0 ]; then
  die "must run as root (through a gsu window), or use --dry-run"
fi
if [ -n "$ROOT" ]; then
  if [ ! -d "$ROOT" ] || [ -L "$ROOT" ]; then die "CR_ROOT must be a real directory"; fi
fi
PATHS="$ROOT/var/lib/console-runner $ROOT/etc/console-runner $ROOT/usr/local/lib/console-runner"

# Refuse a symlink at PATH or any parent below ROOT (or / if no ROOT).
nolink() {
  p=$1
  while [ "$p" != "$ROOT" ] && [ "$p" != / ] && [ -n "$p" ]; do
    [ ! -L "$p" ] || die "refusing symlink: $p"
    p=$(dirname "$p")
  done
}
# Check every path first, so a refusal removes nothing.
for p in $PATHS; do nolink "$p"; done

say() { echo "$NAME: $*"; }
if [ "$DRY" = 1 ]; then
  say "dry run, nothing removed"
  for p in $PATHS; do
    [ ! -e "$p" ] || say "would remove $p"
  done
  [ -n "$ROOT" ] || say "would remove user $USERN (if present)"
  exit 0
fi

for p in $PATHS; do
  [ ! -e "$p" ] || rm -rf --one-file-system -- "$p"
done
if [ -z "$ROOT" ] && getent passwd "$USERN" >/dev/null; then
  userdel "$USERN" || die "userdel $USERN failed (running processes?)"
fi
say "done: removed state, config, code and user $USERN (if they existed)"
