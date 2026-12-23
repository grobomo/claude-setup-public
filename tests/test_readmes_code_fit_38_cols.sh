#!/usr/bin/env bash
# Code lines (fenced or 4-space indented)
# in these READMEs fit a 38-column phone
# screen (#2397, part of #1728).
set -euo pipefail
cd "$(dirname "$0")/.."
FILES=(README.md
  modules/agent-firewall/README.md
  modules/backup/config-snapshot/README.md
  modules/comms-app/README.md
  modules/hardening/logging/README.md
  modules/l1-support/README.md
  modules/video-frames/README.md
  modules/wiki-viewer/README.md)
# shellcheck disable=SC2016
AWK='/^ *```/{f=!f;next}
(f||/^    /)&&length>38{
print FILENAME":"FNR": "$0}'
long=$(awk "$AWK" "${FILES[@]}")
if [ -n "$long" ]; then
  echo "FAIL: code lines over 38 columns:"
  echo "$long"
  exit 1
fi
echo "PASS: ${#FILES[@]} READMEs fit 38 columns"
