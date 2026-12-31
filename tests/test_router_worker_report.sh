#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4519: the router reads the worker's report (structured_output) first.
# Cases: tests/lib/route-parts/part-worker-report.sh, run in the router
# test harness. S=path overrides the script (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
ROUTE_TEST_ONLY=wreport exec bash "$D/tests/test_route_cards_to_workers.sh"
