#!/bin/sh
# renew-claude-logins-root.sh (#3382): run as root from a gsu batch.
# For the manager account (claude) and claude2: run the pinned login
# script in a login shell (runuser -l), then show `claude auth status`
# from a login shell too, so the check sees the new token. Fixed
# accounts and paths: a batch step may only carry plain words.
# Stops at the first failure. Undo: nothing to undo, the old token
# file is replaced only by a working login.
set -eu
S=/opt/claude-setup/modules/claude/second-claude-user/login-claude-with-setup-token.sh
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 2; }
[ -f "$S" ] || { echo "missing $S" >&2; exit 2; }
for u in claude claude2; do
  echo "== login $u"
  runuser -l "$u" -c "$S"
done
for u in claude claude2; do
  echo "== auth status $u"
  runuser -l "$u" -c 'claude auth status'
done
