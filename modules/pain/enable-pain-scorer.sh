#!/bin/sh
# enable-pain-scorer.sh: enable the installed pain-scorer timer
# (#3635, part of #1728). Run install-pain-scorer.sh first: it
# copies the unit files but does not enable them.
#
# Usage (as root): sh enable-pain-scorer.sh
# Runs: systemctl daemon-reload; systemctl enable --now pain-scorer.timer
# Also writes /etc/pain-scorer/env (root, 0644): PAIN_SCORER_REPO from
# REPO= in PLANUSER's board.env, read as that user (lesson 2842).
# Exit 2: not root, a unit file is missing or a symlink, the token
# /etc/credstore/pain-scorer-github is missing or empty (plan R3),
# or no valid PLANUSER / REPO, or the env path is a symlink.
# Env (tests): PAIN_SCORER_ROOT (path prefix; lets non-root run).
set -eu
R=${PAIN_SCORER_ROOT:-}
if [ -z "$R" ] && [ "$(id -u)" != 0 ]; then
  echo "enable-pain-scorer.sh: must run as root" >&2
  exit 2
fi
D=$R/etc/systemd/system
for f in pain-scorer.timer pain-scorer.service; do
  if [ -L "$D/$f" ]; then
    echo "refused: $D/$f is a symlink" >&2
    exit 2
  fi
  if [ ! -f "$D/$f" ]; then
    echo "missing $D/$f: run install-pain-scorer.sh first" >&2
    exit 2
  fi
done
C=$R/etc/credstore/pain-scorer-github
if [ ! -s "$C" ]; then
  echo "missing or empty $C: place the read-only token first (plan R3)" >&2
  exit 2
fi
CONF=$R/etc/claude-sudo-window.conf
U=
[ -f "$CONF" ] && U=$(sed -n 's/^PLANUSER=//p' "$CONF" | head -n 1)
case $U in ''|root|*[!A-Za-z0-9_.-]*)
  echo "no valid PLANUSER= in $CONF" >&2; exit 2 ;; esac
H=$(getent passwd "$U" | cut -d: -f6)
[ -n "$H" ] || { echo "unknown user $U" >&2; exit 2; }
REPO=$(runuser -u "$U" -- cat "$H/.config/claude-setup/board.env" \
  | sed -n 's/^REPO=//p' | head -n 1)
case $REPO in
  */*/*|*/|/*|''|*[!A-Za-z0-9_./-]*)
    echo "no valid REPO=OWNER/NAME in $U board.env" >&2; exit 2 ;; esac
E=$R/etc/pain-scorer
if [ -L "$E" ] || [ -L "$E/env" ]; then
  echo "refused: $E or $E/env is a symlink" >&2
  exit 2
fi
mkdir -p "$E"
printf 'PAIN_SCORER_REPO=%s\n' "$REPO" > "$E/env.tmp"
chmod 0644 "$E/env.tmp"
mv -f "$E/env.tmp" "$E/env"
systemctl daemon-reload
systemctl enable --now pain-scorer.timer
echo "pain-scorer.timer enabled"
