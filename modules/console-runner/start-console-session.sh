#!/bin/sh
# Run one survey or change session in the box (#3496, part of #1199).
# Usage: start-console-session.sh survey|change [FLAGS for the script]
# One runuser call (user console-runner) around one podman run of the
# IMAGE in /etc/console-runner/image.conf (digest only, never a tag).
# The code dir is mounted read-only; a new 0700 session dir under
# /var/lib/console-runner is the --out folder.
# The host /dev/log is mounted at /dev/log in the box so its logs reach
# the host journal; no socket, no start.
# Test mode: CR_ROOT=/tmp/dir puts every path under that dir, needs no
# root and skips chown. PODMAN and RUNUSER override the programs.
set -eu
NAME=start-console-session
ROOT=${CR_ROOT:-}
USERN=console-runner
PODMAN=${PODMAN:-podman}
RUNUSER=${RUNUSER:-runuser}
die() { echo "$NAME: $*" >&2; exit 1; }
case "${1:-}" in
  survey) SCRIPT=run_survey.py ;;
  change) SCRIPT=run_change.py ;;
  *) echo "usage: $NAME.sh survey|change [flags]" >&2; exit 2 ;;
esac
shift
if [ -z "$ROOT" ] && [ "$(id -u)" -ne 0 ]; then
  die "must run as root (or set CR_ROOT for a test tree)"
fi
if [ -n "$ROOT" ] && { [ ! -d "$ROOT" ] || [ -L "$ROOT" ]; }; then
  die "CR_ROOT must be a real directory"
fi
CONF=$ROOT/etc/console-runner/image.conf
CODE=$ROOT/usr/local/lib/console-runner
STATE=$ROOT/var/lib/console-runner
DEVLOG=$ROOT/dev/log
[ -f "$CONF" ] || die "missing $CONF (run install-console-runner.sh)"
[ -d "$CODE" ] || die "missing code dir $CODE"
[ -d "$STATE" ] && [ ! -L "$STATE" ] || die "bad state dir $STATE"
IMAGE=$(sed -n 's/^IMAGE=//p' "$CONF" | head -n 1)
printf '%s\n' "$IMAGE" | grep -Eq '^[a-z0-9./-]+@sha256:[0-9a-f]{64}$' ||
  die "image must be pinned by sha256 digest, not a tag: $IMAGE"
[ -S "$DEVLOG" ] || die "no /dev/log socket at $DEVLOG (the box needs it for its logs)"

SESSION=$(mktemp -d "$STATE/session.XXXXXX") # keeps-tmp: the out folder outlives this script
chmod 0700 "$SESSION"
[ -n "$ROOT" ] || chown "$USERN" "$SESSION"
echo "$NAME: session dir $SESSION"
exec "$RUNUSER" -u "$USERN" -- "$PODMAN" run --rm \
  --volume "$CODE:/code:ro" --volume "$SESSION:/out" \
  --volume "$DEVLOG:/dev/log" --workdir /code \
  "$IMAGE" python3 -I "$SCRIPT" --out /out "$@"
