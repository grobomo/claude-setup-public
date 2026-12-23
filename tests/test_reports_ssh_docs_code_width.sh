#!/usr/bin/env bash
# Fails on any fenced code line over 38 columns (rule 9, #2404).
cd "$(dirname "$0")/.." || exit 1
F="${WIDTH_FILES:-wiki/reports/no-cards-causes.md wiki/reports/rebuild-phase-3.md modules/hardening/ssh/docs/keep-ssh-connections-alive.md}"
bad=$(awk '/^```/{c=!c;next} c&&length>38{print FILENAME":"FNR": "$0}' $F)
if [ -n "$bad" ]; then echo "FAIL wide code lines:"; echo "$bad"; exit 1; fi
echo PASS
