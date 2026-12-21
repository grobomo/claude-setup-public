#!/bin/bash
# Runs the main-takeback harness scenario (#1851).
cd "$(dirname "$0")/.." || exit 1
exec bash tests/harness/run-scenario main-takeback
