#!/usr/bin/env bash
# maintain-backup-repo.sh: retention and integrity check for the restic
# repository (card #1086, plan wiki/plans/backup-and-recovery.md phase 2).
#
# Usage: maintain-backup-repo.sh forget [--no-prune]
#        maintain-backup-repo.sh check
#   forget  keep 24 hourly, 14 daily, 8 weekly, 12 monthly snapshots, drop
#           the rest, then prune (unless --no-prune). Run it with the
#           maintenance key (an append-only login cannot delete).
#   check   restic check --read-data-subset=5% (run weekly).
# Config file: same KEY=VALUE file as backup-claude-state.sh
# (RESTIC_REPOSITORY, RESTIC_PASSWORD_FILE; other known keys are ignored).
# Env (tests): HOME, BACKUP_CONFIG, RESTIC (the restic binary).
# Exit: restic's exit code; 2 config or usage problem; 127 restic missing.
set -euo pipefail

HOME_DIR=${HOME:?}
CONFIG=${BACKUP_CONFIG:-$HOME_DIR/.config/claude-setup/backup.conf}
RESTIC=${RESTIC:-restic}

die() { echo "maintain-backup-repo: $1" >&2; exit "${2:-2}"; }

mode=${1:-}; prune=--prune
case $mode in
  forget) case ${2:-} in '') ;; --no-prune) prune= ;; *) die "usage: $0 forget [--no-prune]" ;; esac ;;
  check) [ $# -eq 1 ] || die "usage: $0 check" ;;
  *) die "usage: $0 forget [--no-prune] | check" ;;
esac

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

export RESTIC_REPOSITORY=${CFG[RESTIC_REPOSITORY]}
export RESTIC_PASSWORD_FILE=$PW
LOG=${CFG[BACKUP_LOG]:-$HOME_DIR/.local/state/claude-setup/backup.log}
mkdir -p "$(dirname "$LOG")"

rc=0
if [ "$mode" = forget ]; then
  # Only our own snapshots (tag claude-state), grouped by host and tag.
  # $prune is deliberately unquoted: empty means no argument.
  # shellcheck disable=SC2086
  "$RESTIC" forget --tag claude-state --group-by host,tags \
    --keep-hourly 24 --keep-daily 14 --keep-weekly 8 --keep-monthly 12 \
    $prune || rc=$?
else
  "$RESTIC" check --read-data-subset=5% || rc=$?
fi
echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) $mode exit=$rc" >> "$LOG"
exit "$rc"
