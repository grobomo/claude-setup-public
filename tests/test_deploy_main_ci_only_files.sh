#!/usr/bin/env bash
# #1569: every modules/vps-builder file a GitHub workflow names runs
# in CI (or is FLEET_RE, applied by Ansible). deploy-main must never
# list one under "root installs these". Same filter as deploy-main:
# root = ROOT_RE minus NOROOT_RE minus FLEET_RE.
# #1574: named in CI is not the same as CI-only. A file that CI lints
# AND root installs goes in ROOT_ALSO_IN_CI, never in NOROOT_RE (that
# would hide a real root install, so a needed gsu run is skipped).
set -u
cd "$(dirname "$0")/.." || exit 1
# Workflow-named files that root really installs (one per line).
ROOT_ALSO_IN_CI='
'
# Self-test (tests/test_deploy_main_ci_only_files_selftest.sh) points
# this at a fake workflow dir.
WORKFLOW_GLOB="${WORKFLOW_GLOB:-.github/workflows/*.yml}"
eval "$(grep -E '^(ROOT_RE|FLEET_RE|NOROOT_RE)=' tools/deploy-main)"
fail=0; n=0
# shellcheck disable=SC2086 # the glob must expand
files=$(grep -ohE 'modules/vps-builder/[A-Za-z0-9_./-]+' \
  $WORKFLOW_GLOB | sort -u)
for f in $files; do
  [ -f "$f" ] || continue
  n=$((n + 1))
  if printf '%s\n' "$ROOT_ALSO_IN_CI" | grep -qxF "$f"; then
    continue
  fi
  root=$(echo "$f" | grep -E "$ROOT_RE" | grep -vE "$NOROOT_RE" \
    | grep -vE "$FLEET_RE")
  if [ -n "$root" ]; then
    echo "FAIL: $f is named in a workflow but deploy-main flags" \
      "it as root. If root installs $f, add it to ROOT_ALSO_IN_CI" \
      "in this test; else add it to NOROOT_RE in tools/deploy-main"
    fail=1
  fi
done
[ "$n" -gt 0 ] || { echo "FAIL: no workflow-named files found"; exit 1; }
[ "$fail" = 0 ] && echo "PASS: $n CI-named vps-builder files not root"
exit "$fail"
