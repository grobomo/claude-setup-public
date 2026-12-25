#!/usr/bin/env bash
# backup-claude-state.sh: one restic backup of the Claude state (card #1079,
# plan wiki/plans/backup-and-recovery.md phase 1, decision 0006).
#
# Paths: see "What is backed up" in the plan. Credentials are excluded.
# Repository and password file come from a config file, never from this
# script. The repository must already exist (restic init is a manual step).
#
# Config file (default ~/.config/claude-setup/backup.conf, or $BACKUP_CONFIG):
# KEY=VALUE lines, read as plain text (never sourced). Keys:
#   RESTIC_REPOSITORY     required (a path, or rest:... / s3:... URL)
#   RESTIC_PASSWORD_FILE  required; mode 600 (refused if group/other can read)
#   BACKUP_EXTRA_PATHS    optional, space separated, extra paths to back up
#   BACKUP_LOG            optional, default ~/.local/state/claude-setup/backup.log
#   BACKUP_INVENTORY      optional, "no" skips the rpm/dnf inventory
#   BACKUP_PROJECTS       optional, "no" skips ~/<project>/ git folders
# Env (tests): HOME, BACKUP_CONFIG, RESTIC (the restic binary).
# Master log (#2934, part of #1728): after the restic run one line, part jobs,
# subject backup-claude-state: job.done (level 1) when restic exits 0 or 3,
# job.failed (level 2) otherwise. Best effort, never changes the exit code.
# Env (tests): MASTER_LOG_CMD replaces tools/master-log.
# Exit: restic's exit code (3 = some files unreadable, snapshot still made);
# 2 config problem; 127 restic missing.
set -euo pipefail

HOME_DIR=${HOME:?}
CONFIG=${BACKUP_CONFIG:-$HOME_DIR/.config/claude-setup/backup.conf}
RESTIC=${RESTIC:-restic}

die() { echo "backup-claude-state: $1" >&2; exit "${2:-2}"; }

[ -f "$CONFIG" ] || die "config file not found: $CONFIG (see the header of this script)"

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
mode=$(stat -c %a "$PW")
case $mode in *00) ;; *) die "password file $PW has mode $mode; chmod 600 it" ;; esac
command -v "$RESTIC" >/dev/null 2>&1 || die "restic is not installed" 127

export RESTIC_REPOSITORY=${CFG[RESTIC_REPOSITORY]}
export RESTIC_PASSWORD_FILE=$PW
LOG=${CFG[BACKUP_LOG]:-$HOME_DIR/.local/state/claude-setup/backup.log}
STATE=$HOME_DIR/.local/state/claude-setup

# Server inventory (best effort), written into the backed-up state folder.
if [ "${CFG[BACKUP_INVENTORY]:-yes}" != no ]; then
  mkdir -p "$STATE/inventory"
  { rpm -qa 2>/dev/null | sort > "$STATE/inventory/rpm-qa.txt"; } || true
  { dnf history list 2>/dev/null > "$STATE/inventory/dnf-history.txt"; } || true
fi

# Paths that exist (restic fails on a missing one).
paths=()
add() { [ -e "$1" ] && paths+=("$1") || true; }
add "$HOME_DIR/.claude/CLAUDE.md"
add "$HOME_DIR/.claude/settings.json"
add "$HOME_DIR/.claude/projects"
add "$HOME_DIR/.claude.json"
add "$STATE"
if [ "${CFG[BACKUP_PROJECTS]:-yes}" != no ]; then
  for d in "$HOME_DIR"/*/; do
    [ -d "${d}.git" ] && add "${d%/}"
  done
fi
for p in ${CFG[BACKUP_EXTRA_PATHS]:-}; do add "$p"; done
[ "${#paths[@]}" -gt 0 ] || die "nothing to back up"

# Credentials are never stored (plan: Excluded).
excludes=(
  --exclude "$HOME_DIR/.claude/.credentials.json"
  --exclude "$HOME_DIR/.config/gh"
  --exclude "$HOME_DIR/.ssh"
  --exclude '.credentials.json'
  --exclude 'id_rsa' --exclude 'id_ecdsa' --exclude 'id_ed25519'
)

mkdir -p "$(dirname "$LOG")"
out=$(mktemp); trap 'rm -f "$out"' EXIT
rc=0
"$RESTIC" backup --tag claude-state "${excludes[@]}" "${paths[@]}" > "$out" 2>&1 || rc=$?
cat "$out"
added=$(grep -m1 'Added to the repository' "$out" || true)
{
  echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) exit=$rc ${added:-no 'Added to the repository' line}"
} >> "$LOG"
# master log: best effort, no output, exit code untouched
if [ "$rc" = 0 ] || [ "$rc" = 3 ]; then ml=job.done lvl=1; else ml=job.failed lvl=2; fi
"${MASTER_LOG_CMD:-$(dirname "$0")/../../../tools/master-log}" add jobs "$ml" "$lvl" \
  backup-claude-state "restic backup exit $rc" </dev/null >/dev/null 2>&1 || true
exit "$rc"
