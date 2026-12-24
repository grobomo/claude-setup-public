#!/bin/bash
# Tests for the tick state file and time budget (#2692).
cd "$(dirname "$0")/.." || exit 1
python3 -I tests/clock/test_tick_budget.py
