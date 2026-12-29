#!/bin/bash
# #3852: replay of a worker run that ends seconds after it opened its PR
# (the tick's PR snapshot and the first fresh lookups predate it). The
# cases live in lib/route-parts/part-ended-pr-race.sh and run in the
# router test harness. S=path overrides the script (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
ROUTE_TEST_ONLY=endrace exec bash "$D/tests/test_route_cards_to_workers.sh"
