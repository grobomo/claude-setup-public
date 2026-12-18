#!/bin/sh
# Root install of the console runner box (#1304, part a of #1295).
# Run ONLY through a gsu window (wiki/howto/approval-queue-gsu.md).
#
# Creates, all idempotent:
#   user  console-runner   system account, no login shell, no sudo,
#                          owns only its state dir
#   /var/lib/console-runner          state dir, 0700, runner-owned
#   /etc/console-runner/image.conf   pinned image digest, root-owned
#   /usr/local/lib/console-runner/   code copy, root-owned
# Refuses (exit 1, nothing written) if any path it writes, or any
# parent below the root, is a symlink.
#
# Usage: install-console-runner.sh [--dry-run]
# Test mode: CR_ROOT=/tmp/dir puts every path under that dir and skips
# useradd/chown, so tests need no root. --dry-run prints and writes
# nothing.
set -eu
NAME=install-console-runner
HERE=$(cd "$(dirname "$0")" && pwd)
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
STATE=$ROOT/var/lib/console-runner
ETC=$ROOT/etc/console-runner
LIB=$ROOT/usr/local/lib/console-runner

# The pinned image: one FROM line, digest only.
FROM=$(sed -n 's/^FROM //p' "$HERE/Containerfile")
case $FROM in
  *[!a-z0-9./@:-]*|"") die "bad FROM line in Containerfile" ;;
esac
printf '%s\n' "$FROM" | grep -Eq '^[a-z0-9./-]+@sha256:[0-9a-f]{64}$' ||
  die "image must be pinned by sha256 digest, not a tag: $FROM"

# Refuse a symlink at PATH or any parent below ROOT (or / if no ROOT).
nolink() {
  p=$1
  while [ "$p" != "$ROOT" ] && [ "$p" != / ] && [ -n "$p" ]; do
    [ ! -L "$p" ] || die "refusing symlink: $p"
    p=$(dirname "$p")
  done
}
# Check every path first, so a refusal writes nothing.
for p in "$STATE" "$ETC" "$ETC/image.conf" "$LIB" "$LIB/console_runner.py" \
  "$LIB/Containerfile"; do
  nolink "$p"
done

say() { echo "$NAME: $*"; }
if [ "$DRY" = 1 ]; then
  say "dry run, nothing written"
  say "would ensure user $USERN (system, nologin, no sudo)"
  say "would create $STATE (0700, owner $USERN)"
  say "would write $ETC/image.conf: IMAGE=$FROM"
  say "would copy console_runner.py and Containerfile to $LIB"
  exit 0
fi

if [ -z "$ROOT" ]; then
  if ! getent passwd "$USERN" >/dev/null; then
    useradd --system --shell /usr/sbin/nologin --no-create-home \
      --home-dir /var/lib/console-runner --user-group "$USERN"
  fi
  [ "$(getent passwd "$USERN" | cut -d: -f7)" = /usr/sbin/nologin ] ||
    die "$USERN has a login shell"
  if id -nG "$USERN" | tr ' ' '\n' | grep -qx wheel; then
    die "$USERN is in wheel"
  fi
  # sudoers can grant rights without wheel; ask sudo itself (root may list others)
  if command -v sudo >/dev/null 2>&1 &&
     ! sudo -l -U "$USERN" 2>&1 | grep -qi 'not allowed to run sudo'; then
    die "$USERN has sudo rights (sudo -l -U $USERN)"
  fi
  OWNER=$USERN
else
  OWNER=$(id -un)
fi

install -d -m 0700 -o "$OWNER" "$STATE"
install -d -m 0755 "$ETC" "$LIB"
tmp=$(mktemp "$ETC/.image.conf.XXXXXX")
printf '# written by install-console-runner.sh (#1304)\nIMAGE=%s\n' "$FROM" > "$tmp"
chmod 0644 "$tmp"
mv -f "$tmp" "$ETC/image.conf"
for f in console_runner.py Containerfile; do
  install -m 0644 "$HERE/$f" "$LIB/$f"
done
say "done: user $USERN, state $STATE, image $FROM"
