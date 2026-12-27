#!/usr/bin/env bash
# The gitleaks download in the leak scan workflow must retry and
# keep its sha256 check (#3392). Usage: [WF=path] bash this
set -u
cd "$(dirname "$0")/.." || exit 1
WF="${1:-.github/workflows/scan-for-leaks.yml}"
rc=0
L=$(grep -E 'curl .*(releases|-o )' "$WF")
for o in --retry\ 3 --retry-all-errors --retry-delay\ 5; do
  case "$L" in *"$o"*) ;; *) echo "FAIL: curl line lacks $o"; rc=1;; esac
done
grep -q 'sha256sum -c' "$WF" || { echo "FAIL: no sha256 check"; rc=1; }
[ $rc = 0 ] && echo "ok: curl retries, sha256 kept"
if [ -z "${1:-}" ]; then
  T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
  sed 's/ --retry[-a-z]* [0-9]*//g' "$WF" > "$T/wf.yml"
  if bash "$0" "$T/wf.yml" >/dev/null; then echo "FAIL: mutant passed"; rc=1; else echo "ok: mutant (no --retry) fails"; fi
fi
exit $rc
