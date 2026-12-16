#!/bin/sh
# pin-browser-tar.sh v1 (#874, #715)
# Writes /etc/claude-setup/browser-tar.env so workers can run
# tools/check-comms-app-browser (it refuses to load a tar it has no pin for).
# Installed as /usr/local/sbin/claude-pin-browser-tar and run by the approval
# queue (wiki/queue/715.steps). No arguments: the paths are fixed.
#
# The account that owns the tar is PLANUSER= of /etc/claude-sudo-window.conf
# (Claude's account), so the public repo holds no name.
# Refuses (exit 2), writing nothing, when:
#   - PLANUSER is missing, unknown or root;
#   - the tar is missing, or the tar or its folder is not owned by PLANUSER;
#   - the tar or its folder is group/world-writable or a symlink;
#   - PIN_TEST=1 is set while running as root (overrides never apply to root).
# Output format = tools/write-browser-tar-env:
#   BROWSER_TAR_OWNER=<owner>   BROWSER_TAR_SHA256=<sha256 of the tar>
# Test-only env overrides (honoured only when PIN_TEST=1): PIN_CONF, PIN_TAR,
# PIN_OUT, PIN_ROOT_OK (skip the root check).
set -eu
refuse() { echo "REFUSED (nothing written): $*" >&2; exit 2; }
CONF=/etc/claude-sudo-window.conf
TAR=/var/tmp/claude-browser-image/claude-browser.tar
OUT=/etc/claude-setup/browser-tar.env
ROOT=0
if [ "${PIN_TEST:-}" = 1 ]; then
  # Never let env overrides steer a root run (they could write any file).
  [ "$(id -u)" != 0 ] || refuse "PIN_TEST overrides are refused when run as root"
  CONF=${PIN_CONF:-$CONF}; TAR=${PIN_TAR:-$TAR}; OUT=${PIN_OUT:-$OUT}
  [ -n "${PIN_ROOT_OK:-}" ] && ROOT=1
fi
[ "$(id -u)" = 0 ] || [ "$ROOT" = 1 ] || refuse "needs root"
OWNER=
if [ -f "$CONF" ]; then OWNER=$(sed -n 's/^PLANUSER=//p' "$CONF" | head -n 1); fi
[ -n "$OWNER" ] || refuse "no PLANUSER= in $CONF"
case $OWNER in *[!A-Za-z0-9_.-]*) refuse "odd PLANUSER" ;; root) refuse "PLANUSER is root" ;; esac
[ -f "$TAR" ] || refuse "no tar: $TAR"
DIR=$(dirname "$TAR")
for f in "$DIR" "$TAR"; do
  [ ! -L "$f" ] || refuse "$f is a symlink"
  [ "$(stat -c %U "$f")" = "$OWNER" ] || refuse "$f is not owned by $OWNER"
  m=$(stat -c %a "$f")
  [ $(( 0$m & 022 )) = 0 ] || refuse "$f is group/world-writable"
done
SUM=$(sha256sum "$TAR" | cut -d' ' -f1)
install -d -o root -g root -m 0755 "$(dirname "$OUT")" 2>/dev/null || mkdir -p "$(dirname "$OUT")"
TMP=$(mktemp "$OUT.XXXXXX")
printf 'BROWSER_TAR_OWNER=%s\nBROWSER_TAR_SHA256=%s\n' "$OWNER" "$SUM" > "$TMP"
chmod 0644 "$TMP"
[ "$(id -u)" != 0 ] || chown root:root "$TMP"
mv -f "$TMP" "$OUT"
echo "pinned $OWNER $SUM"
