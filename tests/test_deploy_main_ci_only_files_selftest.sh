#!/usr/bin/env bash
# #1574: prove ROOT_ALSO_IN_CI works. A fake workflow names a file
# root really installs; listed -> PASS, not listed -> FAIL with the
# hint naming both fixes.
set -u
cd "$(dirname "$0")/.." || exit 1
T=tests/test_deploy_main_ci_only_files.sh
F=modules/vps-builder/install-log-sender-local.sh
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/wf"
echo "run: bash $F" > "$tmp/wf/fake.yml"
rc=0
# Copy the test into tests/ so its cd to the repo root still works.
c1=tests/.selftest-listed-$$.sh; c2=tests/.selftest-empty-$$.sh
trap 'rm -rf "$tmp" "$c1" "$c2"' EXIT
sed "/^ROOT_ALSO_IN_CI='/a $F" "$T" > "$c1"
cp "$T" "$c2"
grep -qxF "$F" "$c1" || { echo "FAIL: list edit missed"; exit 1; }
if out=$(WORKFLOW_GLOB="$tmp/wf/*.yml" bash "$c1"); then
  echo "PASS: listed root file skipped"
else
  echo "FAIL: listed file still flagged: $out"; rc=1
fi
if out=$(WORKFLOW_GLOB="$tmp/wf/*.yml" bash "$c2"); then
  echo "FAIL: unlisted root file passed: $out"; rc=1
elif echo "$out" | grep -q "add it to ROOT_ALSO_IN_CI" &&
     echo "$out" | grep -q "NOROOT_RE in tools/deploy-main"; then
  echo "PASS: unlisted root file FAILs with the hint"
else
  echo "FAIL: wrong message: $out"; rc=1
fi
exit "$rc"
