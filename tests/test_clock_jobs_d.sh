#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests for modules/clock/jobs.d (#2094).
cd "$(dirname "$0")/.." || exit 1
python3 -I tests/clock/test_jobs_d.py
