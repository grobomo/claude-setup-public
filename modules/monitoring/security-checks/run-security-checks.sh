#!/bin/bash
# run-security-checks.sh: the folded daily security checks (#1863, part of
# #1728). Runs the four jobs in order under ONE lock. A job that
# fails hard does not stop the next one; the run exits 1 at the end so
# security-checks.service OnFailure= fires. Exit 1 from a job alone means
# "finding, card already opened" (as SuccessExitStatus=1 did), not a failure.
#   run-security-checks.sh
# Env (test hooks): SEC_LOCK lock file, SEC_JOBS jobs file (one command per
# line, "name<TAB>command[<TAB>envfile[<TAB>every_s]]"), SEC_STATE stamp dir,
# HOME. every_s (#1948): run the job only when its last success is that many
# seconds old (1 h slack), so a daily tick carries the 20-day cert renewal. Each job's env file is loaded
# here, inside that job's subshell only (#1885): jobs never see each other's
# variables (REPO_OWNER differs per file). A job whose envfile is missing is
# skipped ("not installed", exit 0 for that job), so empty ${VAR} words never
# reach it.
# shellcheck disable=SC2016
set -u
here=$(cd "$(dirname "$0")" && pwd -P)
repo=$(cd "$here/../../.." && pwd -P)
lock=${SEC_LOCK:-${XDG_RUNTIME_DIR:-/tmp}/security-checks.lock}
exec 9>"$lock"
if ! flock -n 9; then
  echo "security-checks: another run holds the lock, skipping"
  exit 0
fi
# Order: cheap and local first, the slow leak scan (Claude look) last.
jobs=${SEC_JOBS:-}
if [ -z "$jobs" ]; then
  jobs=$(mktemp); trap 'rm -f "$jobs"' EXIT
  m=$repo/modules
  ec=$HOME/.config/claude-setup
  {
    printf 'sysadmin-scan\t%s\n' "$m/monitoring/sysadmin-scan/run-sysadmin-scan.sh"
    printf 'cloud-cert\t%s\n' "$m/security/cloud-cert/check-cloud-cert-expiry.sh"
    printf 'repo-fingerprints\t/usr/bin/python3 -I %s ${REPO_OWNER} ${REPO_BASELINE} --exclude %s --card %s\t%s\n' \
      "$m/monitoring/repo-fingerprints/check-repo-fingerprints.py" \
      "$repo/wiki/inventory/projects.md" "$repo/tools/board" "$ec/repo-fingerprints.env"
    printf 'token-inventory\t/usr/bin/python3 -I %s --post ${TOKEN_ALERT_TARGET}\t%s\n' \
      "$m/monitoring/token-inventory/check-token-inventory.py" "$ec/token-inventory.env"
    printf 'leak-scan\t: "${GITLEAKS:=$HOME/.local/lib/claude-setup/gitleaks}"; export GITLEAKS; /usr/bin/python3 -I %s ${REPO_OWNER} --card %s\t%s\n' \
      "$m/monitoring/leak-scan/scan-all-repos-for-leaks.py" "$repo/tools/board" "$ec/leak-scan.env"
    printf 'renew-server-cert\t/bin/sh %s "${TLS_VPN_IP}" && systemctl --user try-restart comms-app.service\t%s\t%s\n' \
      "$m/network/private-ca/renew-server-cert.sh" "$ec/private-ca.env" 1728000
  } >"$jobs"
fi
# load_envfile FILE: parse systemd EnvironmentFile format (KEY=VALUE, lines
# starting with # or ; are comments, a value may be in "..." or '...'),
# export each key. Never sourced as shell: no expansion, no commands.
load_envfile() {
  local line k v
  while IFS= read -r line || [ -n "$line" ]; do
    line=${line#"${line%%[![:space:]]*}"}
    line=${line%"${line##*[![:space:]]}"}
    case $line in ''|'#'*|';'*) continue ;; esac
    k=${line%%=*}; v=${line#*=}
    [ "$k" != "$line" ] || continue
    k=${k%"${k##*[![:space:]]}"}
    [[ $k =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
    v=${v#"${v%%[![:space:]]*}"}
    case $v in
      \"*\") v=${v#\"}; v=${v%\"}; v=${v//\\\"/\"}; v=${v//\\\\/\\} ;;
      \'*\') v=${v#\'}; v=${v%\'} ;;
    esac
    export "$k=$v"
  done <"$1"
}
bad=0
state=${SEC_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/claude-setup/security-checks}
mkdir -p "$state" || exit 1
while IFS=$'\t' read -r name cmd envfile every; do
  [ -n "$name" ] || continue
  [ "$envfile" = - ] && envfile=   # "-" = no env file (tab runs collapse in read)
  if [ -n "$envfile" ] && [ ! -f "$envfile" ]; then
    echo "security-checks: $name not installed (no $envfile), skipping"
    continue
  fi
  stamp=$state/$name.ok
  if [ -n "${every:-}" ] && [ -f "$stamp" ]; then
    last=$(cat "$stamp" 2>/dev/null); case $last in ''|*[!0-9]*) last=0 ;; esac
    [ $(( $(date +%s) - last )) -lt $((every - 3600)) ] && continue
  fi
  # ${VAR} words come from this job's own env file, loaded in the subshell.
  ( [ -z "$envfile" ] || load_envfile "$envfile"; eval "$cmd" ); rc=$?
  if [ $rc -gt 1 ]; then
    echo "security-checks: $name failed (exit $rc)" >&2; bad=1
  elif [ -n "${every:-}" ]; then
    date +%s >"$stamp"
  fi
done <"$jobs"
exit $bad
