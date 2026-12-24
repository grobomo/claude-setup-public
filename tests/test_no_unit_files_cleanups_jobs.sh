#!/bin/bash
# Fails if archive-done-cards, gh-limit-alert, log-memory-hogs or secretary has a
# .timer or .service file in the tree: run-cleanups.sh runs them (#2642).
cd "$(dirname "$0")/.." || exit 1
bad=$(git ls-files -co --exclude-standard | grep -E '(^|/)(archive-done-cards|gh-limit-alert|log-memory-hogs|secretary)\.(timer|service)$')
if [ -n "$bad" ]; then echo "FAIL unit files exist:"; echo "$bad"; exit 1; fi
echo "PASS no unit files for the 3 cleanups jobs and secretary"
