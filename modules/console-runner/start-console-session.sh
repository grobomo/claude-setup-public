#!/bin/sh
# Run one survey or change session in the box (#3496, part of #1199).
# Usage: start-console-session.sh survey|change [FLAGS for the script]
#        start-console-session.sh prune [--dry-run] --profile FILE
#        start-console-session.sh stop [console-session-XXXXXX]
# Each session container is named console-session-SUFFIX, SUFFIX being
# the six characters after "session." in its session dir (#3750).
# stop ends the running one: podman stop -t 5 (5 s grace) through
# runuser. With no name it needs exactly one running console-session-*
# container (none: "no running session", exit 1; several: lists them,
# exit 2). A name outside console-session-XXXXXX exits 2. Like prune,
# it needs no image.conf and no /dev/log.
# prune removes the session.* dirs under /var/lib/console-runner whose
# newest file is older than the profile's retention_days (#3549). It needs
# no image.conf, no /dev/log and calls no podman. A symlink named
# session.* is never followed or removed.
# One runuser call (user console-runner) around one podman run of the
# IMAGE in /etc/console-runner/image.conf (digest only, never a tag).
# The code dir is mounted read-only; a new 0700 session dir under
# /var/lib/console-runner is the --out folder.
# The host /dev/log is mounted at /dev/log in the box so its logs reach
# the host journal; no socket, no start.
# survey and change take --credential PATH out of the flags (#4207): PATH
# must be an absolute path to a regular file (no symlink, no ":" or ","),
# given once and not as --credential=PATH, else exit 2 before any podman
# call. That one file is mounted read-only at /run/console-cred and the
# script gets --credential /run/console-cred. The host deletes it (#4572):
# when the box exits with a code other than 0 (error, or stop ending it),
# this script runs the installed credential_intake.py delete on PATH
# (--why box-exit-CODE), prints one line naming the code and exits with
# that code. Exit 0 keeps the file (change session, step 8; delete is
# step 12). A refusal before the box starts deletes nothing.
#
# survey and change set --out /out themselves: a --out (or --out=...) in
# the flags exits 2 and runs nothing, so the log always lands in the
# session dir.
# Test mode: CR_ROOT=/tmp/dir puts every path under that dir, needs no
# root and skips chown. PODMAN and RUNUSER override the programs.
set -eu
NAME=start-console-session
ROOT=${CR_ROOT:-}
USERN=console-runner
PODMAN=${PODMAN:-podman}
RUNUSER=${RUNUSER:-runuser}
die() { echo "$NAME: $*" >&2; exit 1; }
MODE=${1:-}
case "$MODE" in
  survey) SCRIPT=run_survey.py ;;
  change) SCRIPT=run_change.py ;;
  prune|stop) SCRIPT= ;;
  *) echo "usage: $NAME.sh survey|change [flags] | prune [--dry-run] --profile FILE | stop [NAME]" >&2; exit 2 ;;
esac
shift
if [ -z "$ROOT" ] && [ "$(id -u)" -ne 0 ]; then
  die "must run as root (or set CR_ROOT for a test tree)"
fi
if [ -n "$ROOT" ] && { [ ! -d "$ROOT" ] || [ -L "$ROOT" ]; }; then
  die "CR_ROOT must be a real directory"
fi
STATE=$ROOT/var/lib/console-runner
if [ "$MODE" = stop ]; then
  [ $# -le 1 ] || { echo "$NAME: stop takes at most one name" >&2; exit 2; }
  is_name() { case "$1" in
    console-session-[A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9]) return 0 ;;
    *) return 1 ;; esac; }
  if [ $# -eq 1 ]; then
    is_name "$1" || { echo "$NAME: stop: $1 is not a console-session-XXXXXX name" >&2; exit 2; }
    CNAME=$1
  else
    RUNNING=$("$RUNUSER" -u "$USERN" -- "$PODMAN" ps --filter name=console-session- --format '{{.Names}}') ||
      die "podman ps failed"
    # keep only well-formed names, one per line
    RUNNING=$(printf '%s\n' "$RUNNING" | while IFS= read -r n; do
      if is_name "$n"; then echo "$n"; fi; done)
    if [ -z "$RUNNING" ]; then echo "$NAME: no running session" >&2; exit 1; fi
    if [ "$(printf '%s\n' "$RUNNING" | wc -l)" -gt 1 ]; then
      echo "$NAME: several running sessions, name one:" >&2
      printf '%s\n' "$RUNNING" >&2
      exit 2
    fi
    CNAME=$RUNNING
  fi
  "$RUNUSER" -u "$USERN" -- "$PODMAN" stop -t 5 "$CNAME" || die "podman stop $CNAME failed"
  echo "$NAME: stopped $CNAME"
  exit 0
fi
if [ "$MODE" = prune ]; then
  DRY=0; PROFILE=
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY=1; shift ;;
      --profile) [ $# -ge 2 ] || { echo "$NAME: --profile needs a file" >&2; exit 2; }
        PROFILE=$2; shift 2 ;;
      *) echo "$NAME: prune: unknown argument $1" >&2; exit 2 ;;
    esac
  done
  [ -f "$PROFILE" ] || { echo "$NAME: prune needs --profile FILE" >&2; exit 2; }
  DAYS=$(python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1])).get("retention_days")
if isinstance(d,int) and not isinstance(d,bool) and d>0: print(d)' "$PROFILE" 2>/dev/null) || DAYS=
  [ -n "$DAYS" ] || { echo "$NAME: no valid retention_days in $PROFILE" >&2; exit 2; }
  [ -d "$STATE" ] && [ ! -L "$STATE" ] || die "bad state dir $STATE"
  NOW=$(date +%s)
  # -type d does not match a symlink, so a session.* link is skipped
  find "$STATE" -mindepth 1 -maxdepth 1 -type d -name 'session.[A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9]' -print |
  while IFS= read -r d; do
    # newest mtime of any file inside (the dir itself if empty); find does not follow symlinks
    newest=$(find "$d" -type f -printf '%T@\n' | sort -n | tail -n 1)
    [ -n "$newest" ] || newest=$(stat -c %Y "$d")
    newest=${newest%.*}
    if [ $((NOW - newest)) -gt $((DAYS * 86400)) ]; then
      if [ "$DRY" = 1 ]; then echo "$NAME: would remove $(basename "$d")"
      else rm -rf -- "$d" && echo "$NAME: removed $(basename "$d")"; fi
    fi
  done
  exit 0
fi
CREDSRC=
bad_cred() { echo "$NAME: --credential: $*" >&2; exit 2; }
n=$#
while [ "$n" -gt 0 ]; do
  a=$1; shift; n=$((n - 1))
  case "$a" in
    --credential=*) bad_cred "use --credential PATH, not the = form" ;;
    --credential)
      [ -z "$CREDSRC" ] || bad_cred "given twice"
      [ "$n" -gt 0 ] || bad_cred "needs a PATH"
      CREDSRC=$1; shift; n=$((n - 1))
      case "$CREDSRC" in
        /*) ;;
        *) bad_cred "PATH must be absolute" ;;
      esac
      case "$CREDSRC" in
        *:*|*,*) bad_cred "PATH must not hold : or ," ;;
      esac
      [ ! -L "$CREDSRC" ] || bad_cred "$CREDSRC is a symlink"
      [ -f "$CREDSRC" ] || bad_cred "$CREDSRC is not a regular file" ;;
    --out|--out=*|--ou|--ou=*|--o|--o=*) echo "$NAME: $MODE: --out is set by this script, do not pass it" >&2; exit 2 ;;
    *) set -- "$@" "$a" ;;
  esac
done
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
CNAME=console-session-${SESSION##*session.}
run_box() {
  "$RUNUSER" -u "$USERN" -- "$PODMAN" run --rm --name "$CNAME" \
    --volume "$CODE:/code:ro" --volume "$SESSION:/out" \
    --volume "$DEVLOG:/dev/log" "$@"
}
if [ -n "$CREDSRC" ]; then
  exec_args() { run_box --volume "$CREDSRC:/run/console-cred:ro" --workdir /code \
    "$IMAGE" python3 -I "$SCRIPT" --out /out "$@" --credential /run/console-cred; }
else
  exec_args() { run_box --workdir /code "$IMAGE" python3 -I "$SCRIPT" --out /out "$@"; }
fi
rc=0
exec_args "$@" || rc=$?
if [ "$rc" -ne 0 ] && [ -n "$CREDSRC" ]; then
  echo "$NAME: box exited with code $rc, deleting the credential file"
  python3 -I "$CODE/credential_intake.py" delete --path "$CREDSRC" --why "box-exit-$rc" ||
    echo "$NAME: credential delete failed, remove $CREDSRC by hand" >&2
fi
exit "$rc"
