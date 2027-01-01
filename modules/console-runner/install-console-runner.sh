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
#          [--image-tar ABS_PATH --image-sha256 HEX --image-name NAME]
# With the image flags: check the tar's sha256 (else exit 1, nothing
# loaded, image.conf untouched), podman load it as console-runner, read
# the image digest and write NAME@sha256:DIGEST to image.conf.
# PODMAN and RUNUSER override the commands (tests use fakes).
# Test mode: CR_ROOT=/tmp/dir puts every path under that dir and skips
# useradd/chown, so tests need no root. --dry-run prints and writes
# nothing.
set -eu
NAME=install-console-runner
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=${CR_ROOT:-}
USERN=console-runner
DRY=0
TAR='' SHA='' IMGNAME=''
PODMAN=${PODMAN:-podman}
RUNUSER=${RUNUSER:-runuser}
usage() { echo "usage: $NAME.sh [--dry-run] [--image-tar PATH --image-sha256 HEX --image-name NAME]" >&2; exit 2; }
while [ $# -gt 0 ]; do
  case $1 in
    --dry-run) DRY=1; shift ;;
    --image-tar|--image-sha256|--image-name)
      [ $# -ge 2 ] || usage
      case $1 in
        --image-tar) TAR=$2 ;;
        --image-sha256) SHA=$2 ;;
        --image-name) IMGNAME=$2 ;;
      esac
      shift 2 ;;
    *) usage ;;
  esac
done
# The three image flags go together (#4814, decision 0332 option b).
if [ -n "$TAR$SHA$IMGNAME" ]; then
  [ -n "$TAR" ] && [ -n "$SHA" ] && [ -n "$IMGNAME" ] ||
    { echo "$NAME: --image-tar, --image-sha256 and --image-name go together" >&2; exit 2; }
  case $TAR in /*) : ;; *) echo "$NAME: --image-tar must be an absolute path" >&2; exit 2 ;; esac
  [ ! -L "$TAR" ] || { echo "$NAME: --image-tar is a symlink" >&2; exit 2; }
  [ -f "$TAR" ] || { echo "$NAME: --image-tar is not a file" >&2; exit 2; }
  printf '%s\n' "$SHA" | grep -Eq '^[0-9a-f]{64}$' ||
    { echo "$NAME: --image-sha256 must be 64 lowercase hex" >&2; exit 2; }
  # a name without a tag or digest: no ":" or "@"
  printf '%s\n' "$IMGNAME" | grep -Eq '^[a-z0-9][a-z0-9._/-]*$' ||
    { echo "$NAME: --image-name must be a name with no tag or digest" >&2; exit 2; }
fi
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
LEGAL=$LIB/wiki/legal
for p in "$STATE" "$ETC" "$ETC/image.conf" "$LIB" "$LIB/console_runner.py" \
  "$LIB/Containerfile" "$LIB/run_survey.py" "$LIB/run_change.py" "$LIB/fake_console.py" \
  "$LIB/pw_driver.py" "$LIB/log_sender.py" "$LIB/survey_summary.py" \
  "$LIB/change_summary.py" "$LIB/credential_intake.py" "$LIB/export_session.py" "$LIB/check_run_done.py" \
  "$LIB/sign_in.py" "$LIB/start-console-session.sh" "$LIB/providers" "$LIB/providers/fake-console.json" "$LIB/tools" \
  "$LIB/tools/render-consent" "$LIB/tools/check-console-provider" "$LEGAL" \
  "$LEGAL/assisted-setup-consent.template.md" "$LEGAL/consent-profiles"; do
  nolink "$p"
done

say() { echo "$NAME: $*"; }
if [ "$DRY" = 1 ]; then
  say "dry run, nothing written"
  say "would ensure user $USERN (system, nologin, no sudo)"
  say "would create $STATE (0700, owner $USERN)"
  if [ -n "$TAR" ]; then
    say "would check sha256 of $TAR is $SHA, then podman load it as $USERN"
    say "would write $ETC/image.conf: IMAGE=$IMGNAME@sha256:<digest podman reports after the load>"
  else
    say "would write $ETC/image.conf: IMAGE=$FROM"
  fi
  say "would copy console_runner.py, Containerfile, run_survey.py, run_change.py,"
  say "  fake_console.py, pw_driver.py, log_sender.py, survey_summary.py,"
  say "  change_summary.py, credential_intake.py, export_session.py,"
  say "  check_run_done.py, sign_in.py,"
  say "  start-console-session.sh (0755), providers/,"
  say "  render-consent and consent profiles to $LIB"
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

# Loaded image (#4814): hash first, then load, then read the digest.
# Nothing is written before all three pass.
if [ -n "$TAR" ]; then
  got=$(sha256sum < "$TAR" | cut -d' ' -f1)
  [ "$got" = "$SHA" ] || die "sha256 of $TAR is $got, expected $SHA; nothing loaded"
  $RUNUSER -u "$USERN" -- "$PODMAN" load -i "$TAR" >/dev/null || die "podman load failed"
  DIGEST=$($RUNUSER -u "$USERN" -- "$PODMAN" image inspect --format '{{.Digest}}' "$IMGNAME") ||
    die "podman image inspect failed for $IMGNAME"
  printf '%s\n' "$DIGEST" | grep -Eq '^sha256:[0-9a-f]{64}$' ||
    die "podman gave a bad digest for $IMGNAME"
  FROM=$IMGNAME@$DIGEST
fi

install -d -m 0700 -o "$OWNER" "$STATE"
REPO=$(cd "$HERE/../.." && pwd)
install -d -m 0755 "$ETC" "$LIB" "$LIB/providers" "$LIB/tools" \
  "$LEGAL/consent-profiles"
tmp=$(mktemp "$ETC/.image.conf.XXXXXX")
printf '# written by install-console-runner.sh (#1304)\nIMAGE=%s\n' "$FROM" > "$tmp"
chmod 0644 "$tmp"
mv -f "$tmp" "$ETC/image.conf"
for f in console_runner.py Containerfile run_survey.py run_change.py fake_console.py \
  pw_driver.py log_sender.py survey_summary.py change_summary.py credential_intake.py export_session.py check_run_done.py \
  sign_in.py providers/fake-console.json; do
  install -m 0644 "$HERE/$f" "$LIB/$f"
done
install -m 0755 "$HERE/start-console-session.sh" "$LIB/start-console-session.sh"
# run_survey.py finds render-consent at $LIB/tools (ROOT = $LIB, so the
# template and profiles sit under $LIB/wiki/legal).
install -m 0755 "$REPO/tools/render-consent" "$LIB/tools/render-consent"
install -m 0755 "$REPO/tools/check-console-provider" "$LIB/tools/check-console-provider"
install -m 0644 "$REPO/wiki/legal/assisted-setup-consent.template.md" \
  "$LEGAL/assisted-setup-consent.template.md"
for f in "$REPO"/wiki/legal/consent-profiles/*.json; do
  install -m 0644 "$f" "$LEGAL/consent-profiles/$(basename "$f")"
done
say "done: user $USERN, state $STATE, image $FROM"
