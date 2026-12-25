#!/bin/bash
# Group watch beat check (#2829): fake GitHub, fixed times.
cd "$(dirname "$0")/../.." || exit 1
exec python3 -I tests/deadman/test_github_beat_check.py
