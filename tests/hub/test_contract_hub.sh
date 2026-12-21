#!/usr/bin/env bash
# Contract tests against the real hub (#1766).
# A wrapper because live checks take no args.
set -euo pipefail
cd "$(dirname "$0")/../.."
exec python3 -I tests/hub/test_contract.py --target hub
