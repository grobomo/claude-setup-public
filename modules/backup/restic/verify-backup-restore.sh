#!/usr/bin/env bash
# verify-backup-restore.sh: monthly restore test (card #1092, plan
# wiki/plans/backup-and-recovery.md phase 3).
#
# Restores the latest claude-state snapshot into a fresh podman container
# (no network, no host mounts, read-only root fs: the archive arrives
# on stdin and is hashed in the stream, never unpacked) and compares
# each restored file's sha256 with the live file on this machine.
#
# Per file:
#   same mtime, same sha256       -> match
#   same mtime, different sha256  -> MISMATCH (the backup is wrong): fail
#   different mtime               -> changed since the backup: counted, ok
#   live file gone                -> deleted since the backup: counted, ok
# Fails too when the restore holds no files (an empty restore proves nothing).
#
# Config file: same KEY=VALUE file as backup-claude-state.sh.
# Env: HOME, BACKUP_CONFIG, RESTIC (restic binary), PODMAN (podman binary),
#   RESTORE_TEST_IMAGE (default public.ecr.aws/docker/library/debian:12; must already be
#   pulled: --pull=never, no download per run, see "Bandwidth budget").
# Exit: 0 all match; 1 mismatch, empty or failed restore; 2 config problem;
#   127 restic or podman missing.
set -euo pipefail

HOME_DIR=${HOME:?}
CONFIG=${BACKUP_CONFIG:-$HOME_DIR/.config/claude-setup/backup.conf}
RESTIC=${RESTIC:-restic}
PODMAN=${PODMAN:-podman}
IMAGE=${RESTORE_TEST_IMAGE:-public.ecr.aws/docker/library/debian:12}

die() { echo "verify-backup-restore: $1" >&2; exit "${2:-2}"; }

[ $# -eq 0 ] || die "usage: $0 (no arguments)"
[ -f "$CONFIG" ] || die "config file not found: $CONFIG"
declare -A CFG=()
while IFS= read -r line || [ -n "$line" ]; do
  case $line in ''|'#'*) continue ;; esac
  case $line in *=*) ;; *) die "bad line in $CONFIG: $line" ;; esac
  key=${line%%=*}; val=${line#*=}
  case $key in
    RESTIC_REPOSITORY|RESTIC_PASSWORD_FILE|BACKUP_EXTRA_PATHS|BACKUP_LOG|BACKUP_INVENTORY|BACKUP_PROJECTS)
      CFG[$key]=$val ;;
    *) die "unknown key in $CONFIG: $key" ;;
  esac
done < "$CONFIG"

[ -n "${CFG[RESTIC_REPOSITORY]:-}" ] || die "RESTIC_REPOSITORY missing in $CONFIG"
[ -n "${CFG[RESTIC_PASSWORD_FILE]:-}" ] || die "RESTIC_PASSWORD_FILE missing in $CONFIG"
PW=${CFG[RESTIC_PASSWORD_FILE]}
[ -f "$PW" ] || die "password file not found: $PW"
pm=$(stat -c %a "$PW")
case $pm in *00) ;; *) die "password file $PW has mode $pm; chmod 600 it" ;; esac
command -v "$RESTIC" >/dev/null 2>&1 || die "restic is not installed" 127
command -v "$PODMAN" >/dev/null 2>&1 || die "podman is not installed" 127
"$PODMAN" image exists "$IMAGE" || die "image $IMAGE is not pulled (podman pull it once)"

export RESTIC_REPOSITORY=${CFG[RESTIC_REPOSITORY]}
export RESTIC_PASSWORD_FILE=$PW
LOG=${CFG[BACKUP_LOG]:-$HOME_DIR/.local/state/claude-setup/backup.log}
mkdir -p "$(dirname "$LOG")"
out=$(mktemp); trap 'rm -f "$out"' EXIT

# Inside the container: hash each file straight from the tar stream on
# stdin (GNU tar --to-command runs HASH1 per regular file, with the file
# on stdin and TAR_FILENAME/TAR_MTIME set). Nothing is unpacked, so the
# test writes no disk (the root fs is mounted read-only, no tmpfs), however
# large the snapshot (#749: the root disk was full). One NUL-ended record
# per regular file: "MTIME SHA256 /path". TAR_MTIME may carry a fraction.
# shellcheck disable=SC2016  # expanded inside the container, not here
hash1='s=$(sha256sum); f=${TAR_FILENAME#./}; printf "%s %s /%s\0" "${TAR_MTIME%%.*}" "${s%% *}" "${f#/}"'
# shellcheck disable=SC2016
inner=$(printf 'set -eu\nexport HASH1=%q\nexec tar -x -f - --to-command=%q\n' "$hash1" 'bash -c "$HASH1"')

rc=0
set +e
"$RESTIC" dump --tag claude-state latest / |
  "$PODMAN" run --rm -i --network=none --pull=never --read-only \
    --read-only-tmpfs=false "$IMAGE" bash -c "$inner" > "$out"
st=("${PIPESTATUS[@]}")
set -e
[ "${st[0]}" = 0 ] || { echo "verify-backup-restore: restic dump failed (exit ${st[0]})" >&2; rc=1; }
[ "${st[1]}" = 0 ] || { echo "verify-backup-restore: restore in container failed (exit ${st[1]})" >&2; rc=1; }

n=0; bad=0; changed=0; gone=0
if [ "$rc" = 0 ]; then
  while IFS= read -r -d '' rec; do
    mt=${rec%% *}; rest=${rec#* }; sum=${rest%% *}; path=${rest#* }
    if [ ! -f "$path" ]; then gone=$((gone+1)); continue; fi
    if [ "$(stat -c %Y -- "$path")" != "$mt" ]; then changed=$((changed+1)); continue; fi
    n=$((n+1))
    live=$(sha256sum < "$path"); live=${live%% *}
    if [ "$live" != "$sum" ]; then
      bad=$((bad+1))
      [ "$bad" -le 20 ] && echo "MISMATCH $path"
    fi
  done < "$out"
  [ "$bad" = 0 ] || rc=1
  [ "$n" -gt 0 ] || { echo "verify-backup-restore: no file could be compared (empty restore?)" >&2; rc=1; }
fi

summary="restore-test exit=$rc compared=$n mismatch=$bad changed-since-backup=$changed gone=$gone"
echo "$summary"
echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) $summary" >> "$LOG"
exit "$rc"
