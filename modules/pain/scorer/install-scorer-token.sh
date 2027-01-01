#!/bin/sh
# install-scorer-token.sh: root install of the pain scorer's
# read-only GitHub token (#3703, part of #1728).
# Usage (as root, token typed or piped on stdin):
#   sh install-scorer-token.sh
# Writes /etc/credstore/pain-scorer-github (0600 root:root).
# The token must start github_pat_ (fine-grained). It never goes
# to output or argv: only builtins (read, printf) handle it.
# A bad or empty input exits 1 and leaves any old file alone.
# Refuses symlinks. Echo is turned off only on a tty.
# Env (tests): ROOT (path prefix; skips the owner step).
set -eu
if [ "$(id -u)" = 0 ]; then
  [ -z "${ROOT:-}" ] || { echo "ROOT refused as root" >&2; exit 1; }
else
  [ -n "${ROOT:-}" ] || { echo "Run as root." >&2; exit 1; }
fi
R=${ROOT:-}
DC=$R/etc/credstore; TK=$DC/pain-scorer-github
for p in "$R/etc" "$DC" "$TK" "$TK.tmp"; do
  if [ -L "$p" ]; then echo "refused: $p is a symlink" >&2; exit 1; fi
done
if [ -t 0 ]; then
# gsu-prompt: secret (the scorer token, hidden; never a system value)
  printf 'Paste the token (hidden), then Enter: ' >&2
  trap 'stty echo' EXIT INT TERM
  stty -echo
  IFS= read -r TOKEN || true
  stty echo
  trap - EXIT INT TERM
  echo >&2
else
  IFS= read -r TOKEN || true
fi
case ${TOKEN:-} in
  github_pat_?*) ;;
  *) echo "not a github_pat_ token: nothing written" >&2; exit 1 ;;
esac
case $TOKEN in
  *[!A-Za-z0-9_]*) echo "bad characters: nothing written" >&2; exit 1 ;;
esac
mkdir -p "$DC"
rm -f "$TK.tmp"
# Empty file first, chmod, then write: no open window (no umask).
: > "$TK.tmp"
chmod 0600 "$TK.tmp"
printf '%s' "$TOKEN" > "$TK.tmp"
TOKEN=
if [ -z "$R" ]; then chown root:root "$TK.tmp"; fi
mv "$TK.tmp" "$TK"
echo "written: $TK"
