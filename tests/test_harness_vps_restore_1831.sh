#!/bin/bash
# Runs the vps-restore harness scenario (#1831).
cd "$(dirname "$0")/.." || exit 1
exec bash tests/harness/run-scenario vps-restore
