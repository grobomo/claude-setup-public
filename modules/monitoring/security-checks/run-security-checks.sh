#!/bin/bash
# run-security-checks.sh: the folded daily security checks (#1863, part of
# #1728). Runs the four jobs in order under ONE lock. A job that
# fails hard does not stop the next one; the run exits 1 at the end so
# security-checks.service OnFailure= fires. Exit 1 from a job alone means
# "finding, card already opened" (as SuccessExitStatus=1 did), not a failure.
#   run-security-checks.sh
# Env (test hooks): SEC_LOCK lock file, SEC_JOBS jobs file (one command per
# line, "name<TAB>command"), HOME. Env files are loaded by the unit.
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
  {
    printf 'cloud-cert\t%s\n' "$m/security/cloud-cert/check-cloud-cert-expiry.sh"
    printf 'repo-fingerprints\t/usr/bin/python3 -I %s ${REPO_OWNER} ${REPO_BASELINE} --exclude %s --card %s\n' \
      "$m/monitoring/repo-fingerprints/check-repo-fingerprints.py" \
      "$repo/wiki/inventory/projects.md" "$repo/tools/board"
    printf 'token-inventory\t/usr/bin/python3 -I %s --post ${TOKEN_ALERT_TARGET}\n' \
      "$m/monitoring/token-inventory/check-token-inventory.py"
    printf 'leak-scan\t/usr/bin/python3 -I %s ${REPO_OWNER} --card %s\n' \
      "$m/monitoring/leak-scan/scan-all-repos-for-leaks.py" "$repo/tools/board"
  } >"$jobs"
fi
bad=0
while IFS=$'\t' read -r name cmd; do
  [ -n "$name" ] || continue
  # ${VAR} words come from the unit's EnvironmentFile lines.
  ( eval "$cmd" ); rc=$?
  if [ $rc -gt 1 ]; then
    echo "security-checks: $name failed (exit $rc)" >&2; bad=1
  fi
done <"$jobs"
exit $bad
